#!/bin/bash
#
# Hardening de nodes EKS (Amazon Linux 2 e Amazon Linux 2023), alinhado ao CIS Benchmark.
# Executado pelo EC2 Image Builder (component os-hardening) na instância de build.
# Idempotente: pode rodar mais de uma vez na mesma máquina.

set -euo pipefail

LOG_FILE="/var/log/os-hardening.log"
mkdir -p "$(dirname "$LOG_FILE")"
exec > >(tee -a "$LOG_FILE") 2>&1

log() {
  local level="${1:-INFO}"
  shift || true
  echo "$(date '+%Y-%m-%dT%H:%M:%S%z') [$level] $*"
}

###############################################################################
# Parâmetros de ambiente (exportados pelo component do Image Builder)
#
#   HARDENING_TRUSTED_CIDRS     CIDRs liberados no firewall do node (CIDR da VPC do ambiente)
#   HARDENING_LOG_GROUP_PREFIX  prefixo dos log groups do CloudWatch Agent
#   HARDENING_DISABLE_SSHD      true desabilita o sshd e fecha a porta 22
#   HARDENING_TIMEZONE          fuso horário do node
#
# Errar o CIDR deixa o node inacessível para kubelet, webhooks, CoreDNS e targets
# de load balancer; só o SSH sobra, porque tem regra própria.
###############################################################################
TRUSTED_CIDRS="${HARDENING_TRUSTED_CIDRS:-10.10.0.0/16}"
LOG_GROUP_PREFIX="${HARDENING_LOG_GROUP_PREFIX:-acme-eks-nodes}"
TIMEZONE="${HARDENING_TIMEZONE:-America/Sao_Paulo}"

# Padrão 'false': o fluxo de SSH sobre SSM (AWS-StartSSHSession) depende do sshd.
# Sessões do Session Manager e Run Command não dependem. Validar em homologação
# antes de tornar padrão.
DISABLE_SSHD="${HARDENING_DISABLE_SSHD:-false}"

if [[ -r /etc/os-release ]]; then
  # shellcheck disable=SC1091
  . /etc/os-release
fi

OS_ID="${ID:-unknown}"
OS_VERSION="${VERSION_ID:-unknown}"
OS_MAJOR="${OS_VERSION%%.*}"

if [[ "$OS_ID" = "amzn" && "$OS_MAJOR" -ge 2023 ]]; then
  OS_FAMILY="al2023"
  PKG_MGR="dnf"
else
  OS_FAMILY="al2"
  PKG_MGR="yum"
fi

log INFO "Iniciando hardening. Sistema: ID=${OS_ID}, VERSION_ID=${OS_VERSION}, família=${OS_FAMILY}"
log INFO "Parâmetros: TRUSTED_CIDRS='${TRUSTED_CIDRS}', LOG_GROUP_PREFIX='${LOG_GROUP_PREFIX}', DISABLE_SSHD='${DISABLE_SSHD}'"

pkg_installed() {
  rpm -q "$1" >/dev/null 2>&1
}

remove_pkg_if_installed() {
  local pkg="$1"
  if pkg_installed "$pkg"; then
    log INFO "Removendo pacote ${pkg}..."
    $PKG_MGR remove -y "$pkg" || true
  fi
}

###############################################################################
# 1.1 Módulos de kernel e filesystems não utilizados
###############################################################################
disable_kernel_module() {
  local module_name="$1"
  local conf_file="/etc/modprobe.d/${module_name}.conf"

  touch "$conf_file"
  grep -qE "^blacklist[[:space:]]+${module_name}\b" "$conf_file" || echo "blacklist ${module_name}" >>"$conf_file"
  grep -qE "^install[[:space:]]+${module_name}[[:space:]]+/bin/false\b" "$conf_file" || echo "install ${module_name} /bin/false" >>"$conf_file"
}

log INFO "1.1 Desabilitando módulos de kernel não utilizados..."
for module in cramfs freevxfs hfs hfsplus jffs2 usb-storage dccp tipc rds sctp; do
  disable_kernel_module "$module"
done

# /tmp e /dev/shm com noexec,nosuid,nodev (fstab + remount)
log INFO "1.1 Configurando /tmp e /dev/shm com noexec,nosuid,nodev..."
grep -qE '^[^#]*[[:space:]]+/tmp[[:space:]]+' /etc/fstab ||
  printf '%s\n' "tmpfs   /tmp        tmpfs   defaults,rw,noexec,nosuid,nodev,relatime 0   0" >>/etc/fstab
grep -qE '^[^#]*[[:space:]]+/dev/shm[[:space:]]+' /etc/fstab ||
  printf '%s\n' "tmpfs   /dev/shm    tmpfs   defaults,rw,noexec,nosuid,nodev,seclabel 0   0" >>/etc/fstab

for mp in /tmp /dev/shm; do
  if mountpoint -q "$mp"; then
    mount -o remount,noexec,nosuid,nodev "$mp" || log WARN "Falha ao remontar ${mp}."
  else
    log WARN "${mp} não é ponto de montagem dedicado; verifique."
  fi
done

###############################################################################
# 1.2 gpgcheck em todos os repositórios
###############################################################################
log INFO "1.2 Forçando gpgcheck=1..."
[[ -f /etc/yum.conf ]] && sed -i 's/^gpgcheck=0/gpgcheck=1/' /etc/yum.conf || true
[[ -f /etc/dnf/dnf.conf ]] && sed -i 's/^gpgcheck=0/gpgcheck=1/' /etc/dnf/dnf.conf || true
find /etc/yum.repos.d/ -type f -exec sed -i 's/^gpgcheck=0/gpgcheck=1/' {} \; || true

###############################################################################
# 1.4 sysctl e core dumps
###############################################################################
log INFO "1.4 Aplicando sysctl de segurança e desabilitando core dumps..."
SYSCTL_FILE="/etc/sysctl.d/60-kernel_sysctl.conf"
cat >"$SYSCTL_FILE" <<'EOF_SYSCTL'
# Managed by hardening.sh - do not edit manually
kernel.randomize_va_space = 2
kernel.yama.ptrace_scope = 1
EOF_SYSCTL

grep -qE '^[[:space:]]*ProcessSizeMax=0' /etc/systemd/coredump.conf 2>/dev/null ||
  printf '%s\n' "ProcessSizeMax=0" >>/etc/systemd/coredump.conf

sysctl -p "$SYSCTL_FILE" || log WARN "Falha ao aplicar ${SYSCTL_FILE}."

###############################################################################
# 1.5 SELinux
# Desabilitado por compatibilidade com o runtime de containers do node
# (exceção ao CIS, documentar com o time de segurança).
###############################################################################
log INFO "1.5 Ajustando SELinux..."
remove_pkg_if_installed "setroubleshoot"
[[ -f /etc/selinux/config ]] && sed -i 's/^SELINUX=.*/SELINUX=disabled/' /etc/selinux/config || true
if command -v getenforce >/dev/null 2>&1 && [[ "$(getenforce 2>/dev/null || true)" = "Enforcing" ]]; then
  setenforce 0 || log WARN "Falha em setenforce 0."
fi

# Com SELINUX=disabled no AL2023, o módulo cc_selinux do cloud-init procura a linha
# "Current mode" no sestatus, não encontra e deixa cloud-init.service em failed a
# cada boot (mascarando falhas futuras). Quem aplica o disabled é o
# /etc/selinux/config, então remover o módulo não muda o resultado do hardening.
if grep -qE '^[[:space:]]*-[[:space:]]*selinux[[:space:]]*$' /etc/cloud/cloud.cfg 2>/dev/null; then
  log INFO "Removendo módulo selinux de cloud_init_modules..."
  sed -i -E '/^[[:space:]]*-[[:space:]]*selinux[[:space:]]*$/d' /etc/cloud/cloud.cfg
fi

###############################################################################
# 1.6 Banners
###############################################################################
log INFO "1.6 Aplicando banners..."
BANNER_TEXT="Authorized users only. All activity may be monitored and reported."
mkdir -p /etc/update-motd.d
printf '%s\n' "$BANNER_TEXT" >/etc/update-motd.d/30-banner
# /etc/issue{,.net}: banner local e banner de login remoto.
printf '%s\n' "$BANNER_TEXT" | tee /etc/issue{,.net} >/dev/null
for f in /etc/motd /etc/issue{,.net}; do
  [[ -e "$f" ]] || continue
  real="$(readlink -e "$f" || echo "$f")"
  chown root:root "$real" && chmod u-x,go-wx "$real" || true
done

###############################################################################
# 1.7 Atualizações
###############################################################################
log INFO "1.7 Aplicando atualizações de pacotes..."
$PKG_MGR update -y || log WARN "Falha parcial nas atualizações."

###############################################################################
# 2.1 Sincronização de horário (chrony com Amazon Time Sync Service)
###############################################################################
log INFO "2.1 Instalando e configurando chrony..."
$PKG_MGR install -y chrony || log WARN "Falha ao instalar chrony."

if ! grep -Eq '^(server|pool)' /etc/chrony.conf 2>/dev/null; then
  log WARN "/etc/chrony.conf sem servidores; aplicando Amazon Time Sync Service."
  cat >/etc/chrony.conf <<'EOF_CHRONY'
# Managed by hardening.sh - do not edit manually
driftfile /var/lib/chrony/drift
makestep 1.0 3
rtcsync
server 169.254.169.123 prefer iburst minpoll 4 maxpoll 4
EOF_CHRONY
fi

systemctl unmask chronyd.service 2>/dev/null || true
systemctl enable chronyd.service 2>/dev/null || log WARN "Falha ao habilitar chronyd."
systemctl restart chronyd.service 2>/dev/null || log WARN "Falha ao reiniciar chronyd."

if [[ -f /etc/systemd/timesyncd.conf ]]; then
  sed -i 's/^#NTP=.*/NTP=169.254.169.123/' /etc/systemd/timesyncd.conf || true
fi

log INFO "Configurando timezone ${TIMEZONE}..."
if command -v timedatectl >/dev/null 2>&1; then
  timedatectl set-timezone "$TIMEZONE" || log WARN "Falha no timedatectl."
elif [[ -f "/usr/share/zoneinfo/${TIMEZONE}" ]]; then
  ln -sf "/usr/share/zoneinfo/${TIMEZONE}" /etc/localtime
fi

###############################################################################
# 2.2 Remoção de clientes e servidores desnecessários
###############################################################################
log INFO "2.2 Removendo pacotes de rede desnecessários..."
for pkg in ypbind rsh talk telnet openldap-clients avahi-autoipd cups dhcp openldap-servers \
  bind vsftpd httpd dovecot samba squid bluez bluez-libs; do
  remove_pkg_if_installed "$pkg"
done

if systemctl list-unit-files 2>/dev/null | grep -q '^bluetooth\.service'; then
  systemctl disable --now bluetooth.service 2>/dev/null || true
fi

###############################################################################
# 3.4 Firewall
# Entrada: loopback, conexões estabelecidas, SSH (opcional) e CIDRs confiáveis.
# Forward liberado (tráfego de pods). Saída liberada (controle fino via SG/NACL).
###############################################################################
if [[ "$OS_FAMILY" = "al2" ]]; then
  log INFO "3.4 AL2: configurando iptables..."
  $PKG_MGR remove -y firewalld nftables || true
  systemctl mask firewalld.service nftables.service 2>/dev/null || true
  $PKG_MGR install -y iptables iptables-services || true

  for ipt in iptables ip6tables; do
    $ipt -F || true
    $ipt -P INPUT DROP
    $ipt -P OUTPUT DROP
    $ipt -P FORWARD DROP
    $ipt -A INPUT -i lo -j ACCEPT
    $ipt -A OUTPUT -o lo -j ACCEPT
    for proto in tcp udp icmp; do
      $ipt -A OUTPUT -p "$proto" -m state --state NEW,ESTABLISHED -j ACCEPT
      $ipt -A INPUT -p "$proto" -m state --state ESTABLISHED -j ACCEPT
    done
    if [[ "$DISABLE_SSHD" != "true" ]]; then
      $ipt -A INPUT -p tcp --dport 22 -m state --state NEW -j ACCEPT
    fi
  done
  iptables -A INPUT -s 127.0.0.0/8 ! -i lo -j DROP
  ip6tables -A INPUT -s ::1 ! -i lo -j DROP

  for cidr in $TRUSTED_CIDRS; do
    iptables -A INPUT -s "$cidr" -j ACCEPT
    iptables -A OUTPUT -d "$cidr" -j ACCEPT
  done

  service iptables save || true
  service ip6tables save || true
  systemctl unmask iptables.service ip6tables.service 2>/dev/null || true
  systemctl enable --now iptables.service ip6tables.service 2>/dev/null || true
else
  log INFO "3.4 AL2023: configurando nftables..."
  if pkg_installed "firewalld"; then
    systemctl disable --now firewalld 2>/dev/null || true
  fi
  $PKG_MGR install -y nftables || log WARN "Falha ao instalar nftables."

  NFT_CIDR_RULES=""
  for cidr in $TRUSTED_CIDRS; do
    NFT_CIDR_RULES="${NFT_CIDR_RULES}    ip saddr ${cidr} accept"$'\n'
  done
  if [[ -z "$NFT_CIDR_RULES" ]]; then
    log WARN "TRUSTED_CIDRS vazio: nenhuma rede interna liberada."
    NFT_CIDR_RULES="    # TRUSTED_CIDRS vazio"$'\n'
  fi

  if [[ "$DISABLE_SSHD" == "true" ]]; then
    NFT_SSH_RULE="    # porta 22 fechada (HARDENING_DISABLE_SSHD=true)"
  else
    NFT_SSH_RULE="    ct state new tcp dport 22 accept"
  fi

  mkdir -p /etc/sysconfig
  # Heredoc sem aspas de propósito: interpola só as duas variáveis montadas acima.
  cat >/etc/sysconfig/nftables.conf <<EOF_NFT
# Managed by hardening.sh - do not edit manually
flush ruleset

table inet filter {
  chain input {
    type filter hook input priority 0;
    policy drop;

    iif "lo" accept
    ip saddr 127.0.0.0/8 drop
    ct state established,related accept

${NFT_SSH_RULE}

${NFT_CIDR_RULES}  }

  chain forward {
    type filter hook forward priority 0;
    policy accept;
  }

  chain output {
    type filter hook output priority 0;
    policy accept;
  }
}
EOF_NFT

  if nft -c -f /etc/sysconfig/nftables.conf 2>/tmp/nft-validate.log; then
    nft -f /etc/sysconfig/nftables.conf
    log INFO "Regras nftables aplicadas."
  else
    log WARN "Sintaxe nftables inválida; veja /tmp/nft-validate.log."
  fi

  systemctl unmask nftables 2>/dev/null || true
  systemctl enable nftables 2>/dev/null || true
  systemctl restart nftables 2>/dev/null || log WARN "Falha ao iniciar nftables."
fi

###############################################################################
# 4.x cron
###############################################################################
log INFO "Instalando e habilitando crond..."
if [[ "$OS_FAMILY" = "al2023" ]]; then
  $PKG_MGR install -y cronie || log WARN "Falha ao instalar cronie."
else
  $PKG_MGR install -y cronie crontabs || log WARN "Falha ao instalar cron."
fi
systemctl unmask crond 2>/dev/null || true
systemctl enable --now crond 2>/dev/null || log WARN "Falha ao habilitar crond."

mkdir -p /var/spool/cron
[[ -f /var/spool/cron/root ]] || { touch /var/spool/cron/root && chmod 600 /var/spool/cron/root; }

# Substitui um bloco delimitado por BEGIN/END no crontab do root (idempotente).
set_cron_block() {
  local name="$1"
  shift
  sed -i "/^### BEGIN ${name} (managed by hardening) ###\$/,/^### END ${name} ###\$/d" /var/spool/cron/root
  {
    echo "### BEGIN ${name} (managed by hardening) ###"
    printf '%s\n' "$@"
    echo "### END ${name} ###"
  } >>/var/spool/cron/root
}

###############################################################################
# HIDS: OSSEC (instalação local, não interativa)
###############################################################################
log INFO "Instalando dependências do OSSEC..."
[[ "$OS_FAMILY" = "al2" ]] && { amazon-linux-extras install epel -y || log WARN "Falha ao habilitar EPEL."; }
$PKG_MGR install -y git gcc make pcre2-devel openssl-devel systemd-devel file-devel zlib-devel ||
  log WARN "Alguma dependência do OSSEC falhou."

if [[ ! -d /var/ossec-hids ]]; then
  git clone --depth 1 https://github.com/ossec/ossec-hids.git /var/ossec-hids ||
    log WARN "Falha ao clonar o OSSEC."
fi

# preloaded-vars.conf é o modo oficial não interativo: o instalador lê USER_* daqui.
if [[ -d /var/ossec-hids/etc ]]; then
  cat >/var/ossec-hids/etc/preloaded-vars.conf <<'EOF_PRELOAD'
USER_LANGUAGE="br"
USER_NO_STOP="y"
USER_INSTALL_TYPE="local"
USER_DIR="/var/ossec"
USER_DELETE_DIR="n"
USER_ENABLE_ACTIVE_RESPONSE="n"
USER_ENABLE_SYSCHECK="y"
USER_ENABLE_ROOTCHECK="n"
USER_ENABLE_EMAIL="n"
USER_UPDATE="y"
USER_UPDATE_RULES="y"
EOF_PRELOAD
  chmod 644 /var/ossec-hids/etc/preloaded-vars.conf
fi

if [[ -x /var/ossec-hids/install.sh && ! -d /var/ossec ]]; then
  log INFO "Executando o instalador do OSSEC..."
  (cd /var/ossec-hids && ./install.sh) || log WARN "Falha no instalador do OSSEC."
fi

# Monitora /var/log/secure e /var/log/messages (alimenta os metric filters de login
# negado no CloudWatch). Bloco delimitado: idempotente entre execuções.
if [[ -f /var/ossec/etc/ossec.conf ]]; then
  before=$(md5sum /var/ossec/etc/ossec.conf | awk '{print $1}')
  python3 - <<'PY_OSSEC_CONF'
import re, sys
p = '/var/ossec/etc/ossec.conf'
c = open(p).read()
c = re.sub(r'\n*[ \t]*<!-- BEGIN hardening-localfile.*?<!-- END hardening-localfile -->\n*', '\n', c, flags=re.DOTALL)
block = (
    '\n  <!-- BEGIN hardening-localfile (managed by hardening.sh) -->\n'
    '  <localfile>\n    <log_format>syslog</log_format>\n    <location>/var/log/secure</location>\n  </localfile>\n'
    '  <localfile>\n    <log_format>syslog</log_format>\n    <location>/var/log/messages</location>\n  </localfile>\n'
    '  <!-- END hardening-localfile -->\n'
)
if '</ossec_config>' not in c:
    sys.exit('ossec.conf sem </ossec_config>')
open(p, 'w').write(c.replace('</ossec_config>', block + '</ossec_config>', 1))
PY_OSSEC_CONF
  after=$(md5sum /var/ossec/etc/ossec.conf | awk '{print $1}')
  if [[ "$before" != "$after" && -x /var/ossec/bin/ossec-control ]]; then
    /var/ossec/bin/ossec-control restart >/dev/null 2>&1 || true
  fi
fi

# Update diário com lock, timeout, backup das regras e validação dos daemons:
# o instalador retorna 0 mesmo quando o conjunto de regras novo derruba o analysisd.
if [[ -d /var/ossec-hids ]]; then
  cat >/var/ossec-hids/update-ossec.sh <<'EOF_OSSEC_UPDATE'
#!/bin/bash
LOCK=/var/lock/ossec-update.lock
LOG=/var/log/ossec-update.log
{
  echo "=== $(date -u +%FT%TZ) inicio ==="
  flock -n 9 || { echo "lock ocupado, saindo"; exit 0; }
  cd /var/ossec-hids || exit 1

  rm -rf /var/ossec/rules.bak
  cp -a /var/ossec/rules /var/ossec/rules.bak 2>/dev/null || true

  timeout 1800 ./install.sh
  rc=$?
  [ $rc -ne 0 ] && echo "ERRO: install.sh rc=$rc"

  if [ -x /var/ossec/bin/ossec-logtest ] && ! /var/ossec/bin/ossec-logtest -t >/dev/null 2>&1; then
    echo "ERRO: regras invalidas, revertendo para rules.bak"
    logger -t ossec "OSSEC rule validation failed after update; rolling back"
    [ -d /var/ossec/rules.bak ] && rm -rf /var/ossec/rules && mv /var/ossec/rules.bak /var/ossec/rules
  fi

  /var/ossec/bin/ossec-control restart >/dev/null 2>&1
  sleep 15

  if /var/ossec/bin/ossec-control status | grep -qE '^ossec-(analysisd|logcollector|syscheckd|monitord) not running'; then
    echo "ERRO CRITICO: OSSEC nao subiu apos o update"
    logger -t ossec "Stopped OSSEC HIDS: daemons down after update"
    exit 1
  fi

  rm -rf /var/ossec/rules.bak
  echo "OK: update concluido e daemons validados"
} 9>"$LOCK" >>"$LOG" 2>&1
EOF_OSSEC_UPDATE
  chmod 755 /var/ossec-hids/update-ossec.sh
  touch /var/log/ossec-update.log && chmod 640 /var/log/ossec-update.log
  set_cron_block "OSSEC" "0 15 * * * /var/ossec-hids/update-ossec.sh"
fi

if [[ -x /var/ossec/bin/ossec-control ]]; then
  cat >/etc/systemd/system/ossec-startup.service <<'EOF_OSSEC_STARTUP'
[Unit]
Description=Start OSSEC HIDS at boot
After=network-online.target cloud-init.service
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=/var/ossec/bin/ossec-control start
KillMode=process
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF_OSSEC_STARTUP
  systemctl daemon-reload
  systemctl enable ossec-startup || log WARN "Falha ao habilitar ossec-startup."
  /var/ossec/bin/ossec-control start || log WARN "Falha ao iniciar o OSSEC."
fi

###############################################################################
# Antivírus: ClamAV com scan diário de baixa prioridade
###############################################################################
log INFO "Instalando ClamAV..."
if [[ "$OS_FAMILY" = "al2" ]]; then
  $PKG_MGR install -y clamav clamav-update || log WARN "Falha ao instalar ClamAV."
else
  $PKG_MGR install -y clamav1.4 clamav1.4-freshclam ||
    $PKG_MGR install -y clamav clamav-update ||
    log WARN "Falha ao instalar ClamAV."
fi

mkdir -p /var/log/clamav /usr/local/src/quarantine
chmod 700 /usr/local/src/quarantine
touch /var/log/clamav/freshclam.log /var/log/clamav/clamav.log

# Baixa as bases já na AMI, para o primeiro scan do node não falhar.
[[ -x /usr/bin/freshclam ]] && { /usr/bin/freshclam >>/var/log/clamav/freshclam.log 2>&1 || log WARN "freshclam falhou."; }

# Wrapper que emite mensagens em syslog casando com os metric filters do CloudWatch:
#   "ClamAV scan started" / "ClamAV scan completed" / "Stopped clamd scanner: ..."
cat >/usr/local/bin/clamav-scan-wrapper.sh <<'EOF_CLAMAV_WRAPPER'
#!/bin/bash
# Managed by hardening.sh - do not edit manually
set -u
logger -t clamav "ClamAV scan started"
/usr/bin/clamscan -ri / \
  --exclude-dir=/sys --exclude-dir=/proc --exclude-dir=/dev --exclude-dir=/run \
  --exclude-dir=/var/lib/docker --exclude-dir=/var/lib/containerd --exclude-dir=/var/lib/kubelet \
  --log=/var/log/clamav/clamav.log \
  --move=/usr/local/src/quarantine
RC=$?
case $RC in
  0) logger -t clamav "ClamAV scan completed: 0 infections"; exit 0 ;;
  1) logger -t clamav "ClamAV scan completed: infections found"; exit 0 ;;
  *) logger -t clamav "Stopped clamd scanner: clamscan failed with rc=$RC"; exit 1 ;;
esac
EOF_CLAMAV_WRAPPER
chmod 755 /usr/local/bin/clamav-scan-wrapper.sh

# CPUQuota=10% de 1 vCPU e IOWeight baixo para não afetar os pods.
# No crontab, '%' encerra o comando: precisa ir escapado como '\%'.
set_cron_block "CLAMAV" \
  "20 02 * * * /usr/bin/freshclam >> /var/log/clamav/freshclam.log 2>&1" \
  "30 02 * * * systemd-run --scope --slice=clamscan --unit=clamscan-cron -p CPUQuota=10\\% -p IOWeight=10 /usr/local/bin/clamav-scan-wrapper.sh"

if grep -qE '[^\\]%' /var/spool/cron/root; then
  log WARN "Há '%' não escapado em /var/spool/cron/root."
fi

###############################################################################
# auditd: regras da trilha de auditoria
# A regra padrão '-a never,task' não gera trilha nenhuma.
###############################################################################
log INFO "Configurando auditd..."
$PKG_MGR install -y audit || log WARN "Falha ao instalar audit."
mkdir -p /etc/audit/rules.d
cat >/etc/audit/rules.d/50-hardening.rules <<'EOF_AUDIT'
## Managed by hardening.sh - do not edit manually
-w /etc/passwd  -p wa -k identity
-w /etc/shadow  -p wa -k identity
-w /etc/group   -p wa -k identity
-w /etc/gshadow -p wa -k identity
-w /etc/sudoers    -p wa -k scope
-w /etc/sudoers.d/ -p wa -k scope
-w /var/log/audit/ -p wa -k auditlog
-w /etc/audit/     -p wa -k auditconfig
-w /sbin/auditctl  -p x  -k audittools
-w /sbin/auditd    -p x  -k audittools
-w /etc/sysconfig/nftables.conf -p wa -k firewallconfig
-w /usr/bin/sudo -p x -k privileged
-a always,exit -F arch=b64 -S execve -C uid!=euid -F euid=0 -k privesc
EOF_AUDIT
chmod 640 /etc/audit/rules.d/50-hardening.rules

# Regras imutáveis (-e 2) não são usadas: exigem reboot para qualquer ajuste.
if command -v augenrules >/dev/null 2>&1; then
  augenrules --load || log WARN "augenrules --load falhou."
else
  service auditd restart || log WARN "Falha ao recarregar auditd."
fi
systemctl enable auditd 2>/dev/null || true

###############################################################################
# rsyslog: gera /var/log/messages e /var/log/secure no AL2023 (só journald por padrão)
###############################################################################
log INFO "Instalando rsyslog..."
$PKG_MGR install -y rsyslog || log WARN "Falha ao instalar rsyslog."
systemctl unmask rsyslog 2>/dev/null || true

# O rsyslog grava o hostname lido ao subir em toda linha de log. No primeiro boot do
# node ele sobe antes de o cloud-init renomear a máquina; ordenar depois do
# cloud-init evita alertas com o hostname errado.
mkdir -p /etc/systemd/system/rsyslog.service.d
cat >/etc/systemd/system/rsyslog.service.d/10-after-cloud-init.conf <<'EOF_RSYSLOG'
# Managed by hardening.sh - do not edit manually
[Unit]
After=cloud-init.service
EOF_RSYSLOG
systemctl daemon-reload
systemctl enable --now rsyslog 2>/dev/null || log WARN "Falha ao habilitar rsyslog."

###############################################################################
# CloudWatch Agent + collectd (logs de segurança e métricas)
###############################################################################
log INFO "Instalando CloudWatch Agent e collectd..."
$PKG_MGR install -y amazon-cloudwatch-agent collectd || log WARN "Falha ao instalar CloudWatch Agent/collectd."
systemctl stop amazon-cloudwatch-agent 2>/dev/null || true

# Sem o plugin network apontando para 127.0.0.1:25826 (onde o agente escuta), o
# collectd coleta localmente e não envia nada, mesmo com o serviço ativo.
mkdir -p /etc/collectd.d
cat >/etc/collectd.d/10-cloudwatch.conf <<'EOF_COLLECTD'
# Managed by hardening.sh - do not edit manually
LoadPlugin network
<Plugin network>
  Server "127.0.0.1" "25826"
</Plugin>
EOF_COLLECTD

if command -v collectd >/dev/null 2>&1 && ! collectd -t >/dev/null 2>&1; then
  log WARN "collectd -t reprovou a configuração."
fi
systemctl unmask collectd 2>/dev/null || true
systemctl enable collectd || true
systemctl restart collectd || log WARN "Falha ao reiniciar collectd."

CW_CONFIG="/opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.d/file_amazon-cloudwatch-agent.json"
mkdir -p "$(dirname "$CW_CONFIG")"

# Heredoc com aspas para não interpolar os ${aws:...} do agente; o prefixo dos
# log groups entra depois via sed.
cat >"$CW_CONFIG" <<'EOF_CW'
{
  "agent": { "metrics_collection_interval": 60, "run_as_user": "root" },
  "logs": {
    "force_flush_interval": 5,
    "logs_collected": {
      "files": {
        "collect_list": [
          { "file_path": "/var/log/clamav/clamav.log",        "log_group_name": "__LOG_GROUP_PREFIX__-CLAMAV",        "log_stream_name": "{instance_id}", "timestamp_format": "%b %d %H:%M:%S" },
          { "file_path": "/var/log/clamav/freshclam.log",     "log_group_name": "__LOG_GROUP_PREFIX__-CLAMAV-UPDATE", "log_stream_name": "{instance_id}", "timestamp_format": "%b %d %H:%M:%S" },
          { "file_path": "/var/log/messages",                 "log_group_name": "__LOG_GROUP_PREFIX__-messages",      "log_stream_name": "{instance_id}", "timestamp_format": "%b %d %H:%M:%S" },
          { "file_path": "/var/ossec/logs/alerts/alerts.log", "log_group_name": "__LOG_GROUP_PREFIX__-OSSEC-ALERTS",  "log_stream_name": "{instance_id}", "timestamp_format": "%b %d %H:%M:%S" },
          { "file_path": "/var/log/audit/audit.log",          "log_group_name": "__LOG_GROUP_PREFIX__-Audit-log",     "log_stream_name": "{instance_id}", "timestamp_format": "%b %d %H:%M:%S" },
          { "file_path": "/var/log/secure",                   "log_group_name": "__LOG_GROUP_PREFIX__-secure-log",    "log_stream_name": "{instance_id}", "timestamp_format": "%b %d %H:%M:%S" }
        ]
      }
    }
  },
  "metrics": {
    "append_dimensions": {
      "AutoScalingGroupName": "${aws:AutoScalingGroupName}",
      "ImageId": "${aws:ImageId}",
      "InstanceId": "${aws:InstanceId}",
      "InstanceType": "${aws:InstanceType}"
    },
    "metrics_collected": {
      "collectd": { "metrics_aggregation_interval": 60 },
      "disk": { "measurement": ["used_percent"], "metrics_collection_interval": 60, "resources": ["*"] },
      "mem": { "measurement": ["mem_used_percent"], "metrics_collection_interval": 60 },
      "statsd": { "metrics_aggregation_interval": 60, "metrics_collection_interval": 10, "service_address": ":8125" }
    }
  }
}
EOF_CW

sed -i "s|__LOG_GROUP_PREFIX__|${LOG_GROUP_PREFIX}|g" "$CW_CONFIG"

if [[ -x /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl ]]; then
  /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
    -a fetch-config -m ec2 -c file:"$CW_CONFIG" -s ||
    log WARN "Falha no fetch-config do CloudWatch Agent."
fi

###############################################################################
# Servidor SSH (opcional)
# disable + mask é reversível. Não remover openssh-server (levaria o
# ec2-instance-connect) nem openssh-clients (dependência do git).
###############################################################################
if [[ "$DISABLE_SSHD" == "true" ]]; then
  log INFO "Desabilitando e mascarando o sshd..."
  systemctl disable --now sshd 2>/dev/null || true
  systemctl mask sshd.service sshd.socket 2>/dev/null || true
fi

###############################################################################
# Limpeza pré-AMI
# Nenhum dado ou identidade da instância de build pode vazar para os nodes.
###############################################################################
log INFO "Iniciando limpeza pré-AMI..."

# OSSEC: zera filas e logs para o primeiro boot do node refazer o baseline.
if [[ -d /var/ossec ]]; then
  /var/ossec/bin/ossec-control stop >/dev/null 2>&1 || true
  for q in syscheck rids diff; do
    find "/var/ossec/queue/${q}" -mindepth 1 -delete 2>/dev/null || true
  done
  find /var/ossec/logs/archives -type f -delete 2>/dev/null || true
  find /var/ossec/logs -maxdepth 2 -type f -name '*.log' -exec truncate -s 0 {} \; 2>/dev/null || true
fi

# Logs (truncate preserva o inode aberto por daemons em execução).
for f in /var/log/ossec-update.log /var/log/clamav/clamav.log /var/log/clamav/freshclam.log \
  /var/log/messages /var/log/secure /var/log/cron /var/log/maillog /var/log/audit/audit.log \
  /var/log/cloud-init.log /var/log/cloud-init-output.log; do
  if [[ -f "$f" ]]; then
    truncate -s 0 "$f"
  fi
done
find /var/log -type f \( -name '*.gz' -o -name '*.[0-9]' -o -name '*.old' \) -delete 2>/dev/null || true
journalctl --rotate 2>/dev/null || true
journalctl --vacuum-time=1s 2>/dev/null || true

# Históricos de shell e arquivos temporários.
rm -f /root/.bash_history /home/*/.bash_history 2>/dev/null || true
find /tmp /var/tmp -mindepth 1 -delete 2>/dev/null || true

# cloud-init: força reexecução no primeiro boot. CRÍTICO: o bootstrap do EKS
# (nodeadm via user data) depende disso para o node entrar no cluster.
rm -rf /var/lib/cloud/instances/* /var/lib/cloud/instance /var/lib/cloud/data/* /var/lib/cloud/sem/* 2>/dev/null || true

# Identidade: host keys SSH e chaves de usuário (o cloud-init regenera as host
# keys), hostname e machine-id (zerado, não removido).
rm -f /etc/ssh/ssh_host_*_key /etc/ssh/ssh_host_*_key.pub 2>/dev/null || true
rm -f /root/.ssh/authorized_keys /home/*/.ssh/authorized_keys 2>/dev/null || true
: >/etc/hostname
hostnamectl set-hostname localhost 2>/dev/null || true
: >/etc/machine-id
[[ -L /var/lib/dbus/machine-id ]] || : >/var/lib/dbus/machine-id 2>/dev/null || true

# O log desta execução também é zerado: ele já foi capturado pelo Image Builder.
truncate -s 0 "$LOG_FILE" 2>/dev/null || true

echo "Limpeza pré-AMI concluída. Instância pronta para virar AMI."
