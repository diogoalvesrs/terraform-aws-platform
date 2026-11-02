import json
import os
import urllib.request

import boto3
from botocore.exceptions import ClientError

EKS_CLUSTER_NAME = os.environ["EKS_CLUSTER_NAME"]
VERSIONS_AHEAD = int(os.environ["VERSIONS_AHEAD"])
AMI_ARCHITECTURE = os.environ["AMI_ARCHITECTURE"]
NAME_PREFIX = os.environ["NAME_PREFIX"]
COMPONENT_ARN = os.environ["COMPONENT_ARN"]
INFRASTRUCTURE_CONFIG_ARN = os.environ["INFRASTRUCTURE_CONFIG_ARN"]
KEEP_LAST_PER_VERSION = int(os.environ["KEEP_LAST_PER_VERSION"])
RESOURCE_TAGS = json.loads(os.environ["RESOURCE_TAGS_JSON"])
KMS_KEY_ARN = os.environ.get("KMS_KEY_ARN") or None
ROOT_VOLUME_SIZE_GIB = int(os.environ.get("ROOT_VOLUME_SIZE_GIB", "80"))
ROOT_VOLUME_TYPE = os.environ.get("ROOT_VOLUME_TYPE", "gp3")
SLACK_WEBHOOK_SECRET_ARN = os.environ.get("SLACK_WEBHOOK_SECRET_ARN") or None
ARTIFACTS_BUCKET = os.environ.get("ARTIFACTS_BUCKET", "")
TERMINATE_ON_FAILURE = os.environ.get("TERMINATE_ON_FAILURE", "true") == "true"
SCRIPT_MD5 = os.environ.get("SCRIPT_MD5", "")
REGION = os.environ["AWS_REGION"]

# COMPONENT_ARN termina em .../<name>/<semanticVersion>/<buildNumber>
COMPONENT_VERSION = COMPONENT_ARN.rsplit("/", 2)[-2]

BUILDING_STATES = {"PENDING", "CREATING", "BUILDING", "TESTING", "DISTRIBUTING"}
FAILED_STATES = {"FAILED", "CANCELLED"}

eks = boto3.client("eks")
ssm = boto3.client("ssm")
ec2 = boto3.client("ec2")
sts = boto3.client("sts")
secretsmanager = boto3.client("secretsmanager")
imagebuilder = boto3.client("imagebuilder")

ACCOUNT_ID = sts.get_caller_identity()["Account"]


def log(msg):
    print(f"[eks-hardening-pipeline] {msg}")


def handler(event, context):
    # Uma exceção aqui só aparece no log da Lambda; avisa no Slack antes de propagar
    # (ex.: CreateImage negado por KMS/IAM, que senão passaria em silêncio).
    try:
        if event.get("detail-type") == "EC2 Image Builder Image State Change":
            return handle_build_complete(event)
        return handle_orchestration(event)
    except Exception as err:
        post_to_slack(
            f":x: *[{EKS_CLUSTER_NAME}] Erro na Lambda da esteira de hardening*\n"
            f"`{type(err).__name__}: {str(err)[:500]}`\n"
            f"*Log:* `/aws/lambda/{NAME_PREFIX}-{EKS_CLUSTER_NAME}` ({REGION}, conta {ACCOUNT_ID})"
        )
        raise


# ---------------------------------------------------------------------------
# Orquestração: descobre versões alvo, resolve AMI base, garante recipe e
# dispara build (com guardas de idempotência e de build concorrente)
# ---------------------------------------------------------------------------
def handle_orchestration(event):
    cluster_version = eks.describe_cluster(name=EKS_CLUSTER_NAME)["cluster"]["version"]
    major, minor = (int(part) for part in cluster_version.split("."))
    targets = [f"{major}.{minor + offset}" for offset in range(VERSIONS_AHEAD + 1)]

    log(f"Cluster {EKS_CLUSTER_NAME} na versão {cluster_version}. Versões alvo: {targets}")

    results = []
    for eks_version in targets:
        results.append(process_version(eks_version))

    if not any(r["status"] == "build_triggered" for r in results):
        notify_slack_status_summary(results)

    return {"targets": results}


def process_version(eks_version):
    base_ami = resolve_base_ami(eks_version)
    if base_ami is None:
        log(f"[{eks_version}] AMI base ainda não publicada pela AWS; pulando.")
        return {"eks_version": eks_version, "status": "skipped_no_base_ami"}

    # Nome de recipe do Image Builder não aceita ponto: "1.31" vira "1-31"
    recipe_name = f"{NAME_PREFIX}-{eks_version.replace('.', '-')}"

    if is_up_to_date(eks_version, base_ami):
        log(f"[{eks_version}] Já existe AMI atualizada (base_ami={base_ami}, component={COMPONENT_VERSION}). Nada a fazer.")
        return {"eks_version": eks_version, "status": "up_to_date"}

    # ensure_recipe é idempotente: se nada mudou desde a última chamada, devolve
    # o mesmo recipe (mesma versão) sem criar nada novo.
    recipe_arn = ensure_recipe(recipe_name, base_ami)

    if has_build_in_progress(recipe_arn):
        log(f"[{eks_version}] Já existe build em andamento para {recipe_arn}; pulando disparo.")
        return {"eks_version": eks_version, "status": "build_in_progress"}

    image_arn = trigger_build(eks_version, base_ami, recipe_arn)

    log(f"[{eks_version}] Build disparada: {image_arn}")
    return {"eks_version": eks_version, "status": "build_triggered", "image_arn": image_arn}


def resolve_base_ami(eks_version):
    parameter_name = (
        f"/aws/service/eks/optimized-ami/{eks_version}/amazon-linux-2023/"
        f"{AMI_ARCHITECTURE}/standard/recommended/image_id"
    )
    try:
        return ssm.get_parameter(Name=parameter_name)["Parameter"]["Value"]
    except ClientError as err:
        if err.response["Error"]["Code"] == "ParameterNotFound":
            return None
        raise


def is_up_to_date(eks_version, base_ami):
    latest = latest_hardened_ami(eks_version)
    if latest is None:
        return False

    tags = {t["Key"]: t["Value"] for t in latest.get("Tags", [])}
    return (
        tags.get("base-ami-id") == base_ami
        and tags.get("component-version") == COMPONENT_VERSION
        and tags.get("script-md5", "") == SCRIPT_MD5
    )


def latest_hardened_ami(eks_version):
    images = ec2.describe_images(
        Owners=["self"],
        Filters=[
            {"Name": "tag:eks-version", "Values": [eks_version]},
            {"Name": "tag:pipeline", "Values": [NAME_PREFIX]},
        ],
    )["Images"]

    if not images:
        return None

    images.sort(key=lambda img: img["CreationDate"], reverse=True)
    return images[0]


def has_build_in_progress(recipe_arn):
    # O recurso "image" criado por CreateImage herda nome+versão do recipe -
    # só trocar o tipo de recurso no ARN dá o ARN da "image version" correspondente.
    image_version_arn = recipe_arn.replace(":image-recipe/", ":image/")

    latest_build = None
    paginator = imagebuilder.get_paginator("list_image_build_versions")
    for page in paginator.paginate(imageVersionArn=image_version_arn):
        for build in page.get("imageSummaryList", []):
            if latest_build is None or build["dateCreated"] > latest_build["dateCreated"]:
                latest_build = build

    if latest_build is None:
        return False

    return latest_build.get("state", {}).get("status") in BUILDING_STATES


def root_block_device_mappings():
    # Sem isto a recipe herda o disco da AMI base (pequeno e sem criptografia). Quando o
    # launch template do node group nao define disco, o volume do node vem inteiro da
    # AMI, entao ela precisa nascer com o tamanho final e criptografada.
    ebs = {
        "volumeSize": ROOT_VOLUME_SIZE_GIB,
        "volumeType": ROOT_VOLUME_TYPE,
        "encrypted": True,
        "deleteOnTermination": True,
    }
    if KMS_KEY_ARN:
        ebs["kmsKeyId"] = KMS_KEY_ARN
    return [{"deviceName": "/dev/xvda", "ebs": ebs}]


def recipe_disk_matches(detail):
    desired = root_block_device_mappings()[0]["ebs"]
    for mapping in detail.get("blockDeviceMappings", []):
        if mapping.get("deviceName") != "/dev/xvda":
            continue
        ebs = mapping.get("ebs", {})
        return (
            ebs.get("volumeSize") == desired["volumeSize"]
            and ebs.get("volumeType") == desired["volumeType"]
            and ebs.get("encrypted") is True
            and ebs.get("kmsKeyId") == desired.get("kmsKeyId")
        )
    return False


def ensure_recipe(recipe_name, base_ami):
    # ImageRecipeSummary (retorno de list_image_recipes) não tem campo de versão;
    # a versão semântica só vem no ARN (.../<name>/<version>) ou no objeto
    # completo retornado por get_image_recipe.
    existing = list_recipes_by_name(recipe_name)

    if existing:
        latest = max(existing, key=lambda r: semver_key(r["arn"].rsplit("/", 1)[-1]))
        detail = imagebuilder.get_image_recipe(imageRecipeArn=latest["arn"])["imageRecipe"]
        component_arns = {c["componentArn"] for c in detail.get("components", [])}

        # Reaproveita so se base, component E disco baterem; sem a terceira condicao
        # uma recipe antiga sem blockDeviceMappings seria reaproveitada para sempre.
        if detail["parentImage"] == base_ami and COMPONENT_ARN in component_arns and recipe_disk_matches(detail):
            return latest["arn"]

        next_version = bump_patch(detail["version"])
    else:
        next_version = "1.0.0"

    block_device_mappings = root_block_device_mappings()
    response = imagebuilder.create_image_recipe(
        name=recipe_name,
        semanticVersion=next_version,
        parentImage=base_ami,
        components=[{"componentArn": COMPONENT_ARN}],
        blockDeviceMappings=block_device_mappings,
        tags=RESOURCE_TAGS,
    )
    ebs = block_device_mappings[0]["ebs"]
    log(
        f"Novo image recipe criado: {recipe_name} v{next_version} (parentImage={base_ami}, "
        f"disco={ebs['volumeSize']}GiB {ebs['volumeType']} encrypted kms={ebs.get('kmsKeyId') or 'aws/ebs'})"
    )
    cleanup_superseded_recipes(recipe_name, response["imageRecipeArn"])
    return response["imageRecipeArn"]


def cleanup_superseded_recipes(recipe_name, keep_arn):
    # Versoes antigas da recipe seguem referenciando o component anterior e impedem o
    # Terraform de apaga-lo no bump de component_version (ResourceDependencyException).
    # Depois de criar a versao nova elas estao superadas: a Lambda sempre usa a mais
    # recente, e as AMIs ja construidas nao dependem de a recipe continuar existindo.
    for recipe in list_recipes_by_name(recipe_name):
        if recipe["arn"] == keep_arn:
            continue
        try:
            imagebuilder.delete_image_recipe(imageRecipeArn=recipe["arn"])
            log(f"Recipe superada removida: {recipe['arn']}")
        except ClientError as err:
            # ex.: build em andamento a partir dela; fica para o proximo ciclo
            log(f"Nao foi possivel remover a recipe {recipe['arn']}: {err}")


def list_recipes_by_name(recipe_name):
    paginator = imagebuilder.get_paginator("list_image_recipes")
    matches = []
    for page in paginator.paginate(owner="Self", filters=[{"name": "name", "values": [recipe_name]}]):
        matches.extend(page.get("imageRecipeSummaryList", []))
    return matches


def semver_key(version):
    return tuple(int(part) for part in version.split("."))


def bump_patch(version):
    major, minor, patch = semver_key(version)
    return f"{major}.{minor}.{patch + 1}"


def ensure_distribution_config(eks_version):
    # O nome da AMI só pode ser definido aqui (na distribution configuration),
    # e queremos a versão do EKS visível nele - por isso uma distribution
    # configuration por versão, criada sob demanda (mesmo padrão do recipe).
    name = f"{NAME_PREFIX}-{eks_version.replace('.', '-')}-dist"
    arn = f"arn:aws:imagebuilder:{REGION}:{ACCOUNT_ID}:distribution-configuration/{name}"

    try:
        imagebuilder.get_distribution_configuration(distributionConfigurationArn=arn)
        return arn
    except ClientError as err:
        if err.response["Error"]["Code"] != "ResourceNotFoundException":
            raise

    ami_distribution_configuration = {
        "name": f"{NAME_PREFIX}-eks-{eks_version}-{{{{ imagebuilder:buildDate }}}}",
        "amiTags": RESOURCE_TAGS,
    }
    if KMS_KEY_ARN:
        ami_distribution_configuration["kmsKeyId"] = KMS_KEY_ARN

    response = imagebuilder.create_distribution_configuration(
        name=name,
        distributions=[
            {
                "region": REGION,
                "amiDistributionConfiguration": ami_distribution_configuration,
            }
        ],
        tags=RESOURCE_TAGS,
    )
    log(f"Nova distribution configuration criada: {name}")
    return response["distributionConfigurationArn"]


def trigger_build(eks_version, base_ami, recipe_arn):
    tags = dict(RESOURCE_TAGS)
    tags.update(
        {
            "eks-version": eks_version,
            "base-ami-id": base_ami,
            "component-version": COMPONENT_VERSION,
            "script-md5": SCRIPT_MD5,
            "pipeline": NAME_PREFIX,
            "hardening": "pci",
        }
    )

    distribution_config_arn = ensure_distribution_config(eks_version)

    # imageTestsEnabled=False: o component só tem fases build/validate (sem
    # "test"), e a fase de teste do Image Builder sobe uma instância NOVA a
    # partir da AMI recém-criada sem nenhum user-data de bootstrap do EKS - a
    # limpeza pré-AMI do script (reset de cloud-init/ssh host keys/machine-id,
    # pensada para o boot real de um node via nodeadm) trava o bootstrap do
    # agente de teste (TOE) nessa instância genérica. A fase validate (que já
    # roda no build workflow, na mesma instância) cobre as checagens que temos.
    response = imagebuilder.create_image(
        imageRecipeArn=recipe_arn,
        infrastructureConfigurationArn=INFRASTRUCTURE_CONFIG_ARN,
        distributionConfigurationArn=distribution_config_arn,
        imageTestsConfiguration={"imageTestsEnabled": False},
        tags=tags,
    )
    return response["imageBuildVersionArn"]


# ---------------------------------------------------------------------------
# Conclusão de build: tagueia a AMI de saída (+ snapshots) e roda a retenção
# ---------------------------------------------------------------------------
def handle_build_complete(event):
    # O schema real do evento (aws.imagebuilder@EC2ImageBuilderImageStateChange,
    # via EventBridge schema registry) só tem previous-state/state dentro de
    # "detail" - o ARN do recurso vem no envelope padrão do EventBridge, em
    # "resources" (nível raiz do evento), não dentro de "detail".
    resources = event.get("resources", [])
    image_build_version_arn = resources[0] if resources else None

    image = imagebuilder.get_image(imageBuildVersionArn=image_build_version_arn)["image"]

    state = image.get("state", {})
    if state.get("status") in FAILED_STATES:
        source_tags = imagebuilder.list_tags_for_resource(resourceArn=image_build_version_arn)["tags"]
        notify_slack_failure(image_build_version_arn, state, source_tags)
        return {"status": state["status"].lower(), "eks_version": source_tags.get("eks-version")}

    amis = image.get("outputResources", {}).get("amis", [])
    if not amis:
        log(f"Build {image_build_version_arn} concluída sem AMIs de saída (ex.: apenas container). Nada a fazer.")
        return {"status": "no_amis"}

    source_tags = imagebuilder.list_tags_for_resource(resourceArn=image_build_version_arn)["tags"]
    eks_version = source_tags.get("eks-version")

    ami_ids = [ami["image"] for ami in amis]
    tag_amis_and_snapshots(ami_ids, source_tags)

    retention_actions = []
    if eks_version:
        retention_actions = run_retention(eks_version)

    notify_slack(eks_version, ami_ids, source_tags, retention_actions)

    return {"status": "tagged_and_retained", "eks_version": eks_version, "amis": ami_ids}


def fetch_slack_webhook_url():
    if not SLACK_WEBHOOK_SECRET_ARN:
        return None
    try:
        return secretsmanager.get_secret_value(SecretId=SLACK_WEBHOOK_SECRET_ARN)["SecretString"]
    except ClientError as err:
        log(f"Falha ao ler o secret do webhook do Slack; notificação pulada: {err}")
        return None


def post_to_slack(text):
    webhook_url = fetch_slack_webhook_url()
    if not webhook_url:
        return

    body = json.dumps({"text": text}).encode("utf-8")
    request = urllib.request.Request(
        webhook_url,
        data=body,
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    try:
        with urllib.request.urlopen(request, timeout=10) as response:
            response.read()
    except Exception as err:  # notificação não pode derrubar o pós-processamento
        log(f"Falha ao notificar o Slack: {err}")


def notify_slack(eks_version, ami_ids, source_tags, retention_actions=None):
    lines = [f":white_check_mark: *[{EKS_CLUSTER_NAME}] Nova AMI de hardening PCI disponível*"]
    lines.append(f"*Versão do control plane no EKS:* {eks_version}")
    for ami_id in ami_ids:
        console_url = f"https://{REGION}.console.aws.amazon.com/ec2/home?region={REGION}#ImageDetails:imageId={ami_id}"
        lines.append(f"*AMI:* <{console_url}|`{ami_id}`> ({REGION}, conta {ACCOUNT_ID})")
    lines.append(f"*Base AMI:* `{source_tags.get('base-ami-id', '?')}`")
    lines.append(f"*Component version:* {source_tags.get('component-version', '?')}")
    lines.append(f"*Script md5:* `{source_tags.get('script-md5', '?')}`")
    lines.append(f"*Ambiente:* {RESOURCE_TAGS.get('Environment', '?')}")

    for action in retention_actions or []:
        if action["action"] == "deleted":
            lines.append(f":wastebasket: AMI anterior `{action['ami_id']}` removida (retenção mantém só a mais recente).")
        elif action["action"] == "skipped_in_use":
            lines.append(
                f":warning: AMI anterior `{action['ami_id']}` *não foi removida*: "
                "ainda referenciada em um launch template ou usada por uma instância. Verificar manualmente."
            )

    post_to_slack("\n".join(lines))


def notify_slack_failure(image_build_version_arn, state, source_tags):
    status = state.get("status")
    title = "Build de AMI de hardening PCI falhou" if status == "FAILED" else "Build de AMI de hardening PCI cancelada"
    lines = [f":x: *[{EKS_CLUSTER_NAME}] {title}*"]
    lines.append(f"*Versão do control plane no EKS:* {source_tags.get('eks-version', '?')}")
    lines.append(f"*Motivo:* {(state.get('reason') or 'não informado pelo Image Builder')[:500]}")
    lines.append(f"*Build:* `{image_build_version_arn}`")
    lines.append(f"*Base AMI:* `{source_tags.get('base-ami-id', '?')}`")
    lines.append(f"*Component version:* {source_tags.get('component-version', '?')}")
    if ARTIFACTS_BUCKET:
        lines.append(f"*Logs:* `s3://{ARTIFACTS_BUCKET}/image-builder-logs/`")

    if status == "FAILED" and not TERMINATE_ON_FAILURE:
        instance_ids = preserved_build_instances(image_build_version_arn)
        if instance_ids:
            lines.append(
                f":warning: Instância de build preservada para investigação: {', '.join(f'`{i}`' for i in instance_ids)} "
                "- terminar depois de investigar."
            )

    lines.append("A AMI em uso não muda; a próxima tentativa é no próximo ciclo do schedule.")
    lines.append(f"*Ambiente:* {RESOURCE_TAGS.get('Environment', '?')} ({REGION}, conta {ACCOUNT_ID})")

    post_to_slack("\n".join(lines))


def preserved_build_instances(image_build_version_arn):
    # O Image Builder tagueia a instância de build com Ec2ImageBuilderArn = ARN da build.
    try:
        reservations = ec2.describe_instances(
            Filters=[
                {"Name": "tag:Ec2ImageBuilderArn", "Values": [image_build_version_arn]},
                {"Name": "instance-state-name", "Values": ["pending", "running", "stopping", "stopped"]},
            ]
        )["Reservations"]
    except ClientError as err:
        log(f"Falha ao procurar a instância de build preservada: {err}")
        return []
    return [i["InstanceId"] for r in reservations for i in r["Instances"]]


def notify_slack_status_summary(results):
    lines = [f":information_source: *[{EKS_CLUSTER_NAME}] Verificação diária - nenhuma AMI nova para hardening*"]

    for result in results:
        eks_version = result["eks_version"]
        status = result["status"]

        if status == "up_to_date":
            latest = latest_hardened_ami(eks_version)
            if latest:
                created = latest["CreationDate"][:10]
                lines.append(f"*{eks_version}* → `{latest['ImageId']}` (gerada em {created})")
            else:
                lines.append(f"*{eks_version}* → em dia, mas AMI não encontrada (inesperado)")
        elif status == "skipped_no_base_ami":
            lines.append(f"*{eks_version}* → AMI base ainda não publicada pela AWS")
        elif status == "build_in_progress":
            lines.append(f"*{eks_version}* → build já em andamento")
        else:
            lines.append(f"*{eks_version}* → {status}")

    lines.append(f"*Ambiente:* {RESOURCE_TAGS.get('Environment', '?')}")

    post_to_slack("\n".join(lines))


def tag_amis_and_snapshots(ami_ids, source_tags):
    tags = dict(RESOURCE_TAGS)
    tags.update(source_tags)
    tag_list = [{"Key": k, "Value": v} for k, v in tags.items()]

    resources = list(ami_ids)
    for ami_id in ami_ids:
        resources.extend(snapshot_ids_for_ami(ami_id))

    ec2.create_tags(Resources=resources, Tags=tag_list)
    log(f"Tags aplicadas em {resources}: {tags}")


def snapshot_ids_for_ami(ami_id):
    images = ec2.describe_images(ImageIds=[ami_id])["Images"]
    if not images:
        return []
    return [
        mapping["Ebs"]["SnapshotId"]
        for mapping in images[0].get("BlockDeviceMappings", [])
        if "Ebs" in mapping and "SnapshotId" in mapping["Ebs"]
    ]


def run_retention(eks_version):
    images = ec2.describe_images(
        Owners=["self"],
        Filters=[
            {"Name": "tag:eks-version", "Values": [eks_version]},
            {"Name": "tag:pipeline", "Values": [NAME_PREFIX]},
        ],
    )["Images"]
    images.sort(key=lambda img: img["CreationDate"], reverse=True)

    stale = images[KEEP_LAST_PER_VERSION:]
    if not stale:
        log(f"[{eks_version}] Retenção: nada a deletar ({len(images)} AMI(s), limite={KEEP_LAST_PER_VERSION}).")
        return []

    # Launch templates cobrem os node groups gerenciados. O Karpenter nao mantem launch
    # templates permanentes (a AMI fica no EC2NodeClass), entao tambem protege toda AMI
    # que alguma instancia ainda usa.
    referenced_ami_ids = ami_ids_referenced_by_launch_templates() | ami_ids_used_by_instances()

    actions = []
    for image in stale:
        ami_id = image["ImageId"]
        if ami_id in referenced_ami_ids:
            log(f"[{eks_version}] AMI {ami_id} não foi removida: ainda referenciada em um launch template ou usada por uma instância. Verificar manualmente.")
            actions.append({"ami_id": ami_id, "action": "skipped_in_use"})
            continue

        snapshot_ids = snapshot_ids_for_ami(ami_id)
        ec2.deregister_image(ImageId=ami_id)
        for snapshot_id in snapshot_ids:
            try:
                ec2.delete_snapshot(SnapshotId=snapshot_id)
            except ClientError as err:
                log(f"Falha ao deletar snapshot {snapshot_id} da AMI {ami_id}: {err}")
        log(f"[{eks_version}] AMI antiga deletada: {ami_id} (snapshots: {snapshot_ids})")
        actions.append({"ami_id": ami_id, "action": "deleted"})

    return actions


def ami_ids_referenced_by_launch_templates():
    referenced = set()

    lt_paginator = ec2.get_paginator("describe_launch_templates")
    launch_templates = []
    for page in lt_paginator.paginate():
        launch_templates.extend(page["LaunchTemplates"])

    version_paginator = ec2.get_paginator("describe_launch_template_versions")
    for lt in launch_templates:
        for page in version_paginator.paginate(LaunchTemplateId=lt["LaunchTemplateId"]):
            for version in page["LaunchTemplateVersions"]:
                image_id = version.get("LaunchTemplateData", {}).get("ImageId")
                if image_id:
                    referenced.add(image_id)

    return referenced


def ami_ids_used_by_instances():
    used = set()
    paginator = ec2.get_paginator("describe_instances")
    for page in paginator.paginate(
        Filters=[{"Name": "instance-state-name", "Values": ["pending", "running", "stopping", "stopped"]}]
    ):
        for reservation in page["Reservations"]:
            for instance in reservation["Instances"]:
                used.add(instance["ImageId"])
    return used
