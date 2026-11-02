locals {
  provisioned = var.billing_mode == "PROVISIONED"

  # Atributos que a AWS exige em attribute-definitions:
  # chaves da tabela + chaves de GSI + range keys de LSI. Nada mais.
  required_attribute_names = distinct(compact(concat(
    [var.hash_key, var.range_key],
    [for gsi in var.global_secondary_indexes : gsi.hash_key],
    [for gsi in var.global_secondary_indexes : gsi.range_key],
    [for lsi in var.local_secondary_indexes : lsi.range_key],
  )))

  declared_attribute_names = [for a in var.attributes : a.name]

  missing_attributes = setsubtract(local.required_attribute_names, local.declared_attribute_names)
  extra_attributes   = setsubtract(local.declared_attribute_names, local.required_attribute_names)
}

# Tags padrão centralizadas no módulo finops-tags: owner, ambiente e centro de
# custo são validados contra listas fechadas, e sinônimos de ambiente são
# normalizados. Errar um valor quebra no plan, não no rateio de custo.
module "finops_tags" {
  source = "../finops-tags"

  # coalesce() falha quando todos os argumentos são vazios; daí o operador ternário.
  finops_owner       = var.finops_owner == null ? "" : var.finops_owner
  finops_env         = var.finops_env == null ? "" : var.finops_env
  raw_environment    = var.app_local
  finops_service     = var.finops_service == null ? "" : var.finops_service
  finops_workload    = var.finops_workload == null ? "" : var.finops_workload
  finops_cost_center = var.finops_cost_center == null ? "" : var.finops_cost_center
  identifier         = var.table_name
}

resource "aws_dynamodb_table" "this" {
  name         = var.table_name
  billing_mode = var.billing_mode
  table_class  = var.table_class

  hash_key  = var.hash_key
  range_key = var.range_key

  # A AWS rejeita capacity com billing_mode = PAY_PER_REQUEST.
  read_capacity  = local.provisioned ? var.read_capacity : null
  write_capacity = local.provisioned ? var.write_capacity : null

  deletion_protection_enabled = var.deletion_protection_enabled

  stream_enabled   = var.stream_enabled
  stream_view_type = var.stream_enabled ? var.stream_view_type : null

  dynamic "attribute" {
    for_each = var.attributes
    content {
      name = attribute.value.name
      type = attribute.value.type
    }
  }

  dynamic "global_secondary_index" {
    for_each = var.global_secondary_indexes
    content {
      name               = global_secondary_index.value.name
      hash_key           = global_secondary_index.value.hash_key
      range_key          = global_secondary_index.value.range_key
      projection_type    = global_secondary_index.value.projection_type
      non_key_attributes = global_secondary_index.value.non_key_attributes
      read_capacity      = local.provisioned ? global_secondary_index.value.read_capacity : null
      write_capacity     = local.provisioned ? global_secondary_index.value.write_capacity : null
    }
  }

  dynamic "local_secondary_index" {
    for_each = var.local_secondary_indexes
    content {
      name               = local_secondary_index.value.name
      range_key          = local_secondary_index.value.range_key
      projection_type    = local_secondary_index.value.projection_type
      non_key_attributes = local_secondary_index.value.non_key_attributes
    }
  }

  dynamic "ttl" {
    for_each = var.ttl_attribute_name != null ? [1] : []
    content {
      enabled        = true
      attribute_name = var.ttl_attribute_name
    }
  }

  point_in_time_recovery {
    enabled = var.point_in_time_recovery_enabled
  }

  server_side_encryption {
    # enabled = false NÃO significa dado em claro: o DynamoDB sempre criptografa em
    # repouso com chave gerenciada pela AWS. true + kms_key_arn troca para uma CMK,
    # que dá controle de rotação e política, mas cobra por request de KMS.
    enabled     = var.server_side_encryption_kms_key_arn != null
    kms_key_arn = var.server_side_encryption_kms_key_arn
  }

  tags = merge(
    { Name = var.table_name },
    module.finops_tags.tags,
    var.tags
  )

  lifecycle {
    precondition {
      condition     = local.provisioned ? (var.read_capacity != null && var.write_capacity != null) : true
      error_message = "billing_mode = PROVISIONED exige read_capacity e write_capacity."
    }

    precondition {
      condition     = local.provisioned ? true : (var.read_capacity == null && var.write_capacity == null)
      error_message = "read_capacity/write_capacity não podem ser definidos com billing_mode = PAY_PER_REQUEST."
    }

    precondition {
      condition     = length(local.missing_attributes) == 0
      error_message = "Estes atributos são usados como chave mas não estão em var.attributes: ${join(", ", local.missing_attributes)}"
    }

    precondition {
      condition     = length(local.extra_attributes) == 0
      error_message = "var.attributes declara atributos que não são chave de nada: ${join(", ", local.extra_attributes)}. DynamoDB é schemaless: só atributos de chave entram aqui, senão a AWS retorna ValidationException."
    }

    precondition {
      condition     = length(var.local_secondary_indexes) > 0 ? var.range_key != null : true
      error_message = "LSI exige que a tabela tenha range_key definido."
    }
  }
}

# Policy de recurso opcional (ex.: perímetro de rede com aws:SourceVpce).
resource "aws_dynamodb_resource_policy" "this" {
  count = var.resource_policy != null ? 1 : 0

  resource_arn = aws_dynamodb_table.this.arn
  policy       = var.resource_policy
}
