#!/usr/bin/env bash
# server-bootstrap: bring a fresh Linux server to a sane baseline.
# System hardening, Docker, BBR, basic monitoring and backup scaffolding.
# Safety: --dry-run prints the plan, --check is read-only, real runs need
# root and an explicit confirmation (or --yes).
set -euo pipefail

MODE="run"
for arg in "$@"; do
  case "$arg" in
    --dry-run) MODE="dry-run" ;;
    --check)   MODE="check" ;;
    --yes)     YES=1 ;;
    -h|--help) echo "usage: bootstrap.sh [--dry-run|--check] [--yes]"; exit 0 ;;
    *) echo "unknown argument: $arg" >&2; exit 2 ;;
  esac
done

plan() {
  cat <<'PLAN'
1. Update package index, install base tools (curl, git, ufw, fail2ban, unattended-upgrades)
2. Harden SSH: key-only auth, no root password login (keeps your existing key working)
3. Firewall: allow SSH + 80/443, deny the rest by default
4. Enable BBR congestion control + fq qdisc (sysctl, persisted)
5. Install Docker Engine + compose plugin, enable service
6. Monitoring basics: node-exporter-style health endpoint script + log rotation
7. Backup scaffolding: /opt/backup with a dated tarball cron template (you fill in targets)
PLAN
}

check() {
  echo "os:        $(. /etc/os-release 2>/dev/null && echo "$PRETTY_NAME" || uname -s)"
  echo "kernel:    $(uname -r)"
  echo "bbr:       $(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null || echo unknown)"
  echo "docker:    $(command -v docker >/dev/null && docker --version || echo not-installed)"
  echo "ufw:       $(command -v ufw >/dev/null && echo present || echo not-installed)"
  echo "ssh port:  $(ss -tlnp 2>/dev/null | grep -oE ':22\b' | head -1 || echo unknown)"
}

run_step() { echo "+ $*"; "$@"; }

apply() {
  if [ "$(id -u)" -ne 0 ]; then echo "real run needs root" >&2; exit 1; fi
  if [ "${YES:-0}" != "1" ]; then
    read -r -p "Apply the plan above to this machine? [y/N] " ans
    case "$ans" in y|Y) ;; *) echo "aborted"; exit 0 ;; esac
  fi
  export DEBIAN_FRONTEND=noninteractive
  run_step apt-get update -y
  run_step apt-get install -y curl git ufw fail2ban unattended-upgrades ca-certificates
  # SSH hardening (drop-in, does not touch your authorized_keys)
  mkdir -p /etc/ssh/sshd_config.d
  cat > /etc/ssh/sshd_config.d/99-bootstrap.conf <<'EOF'
PasswordAuthentication no
PermitRootLogin prohibit-password
EOF
  run_step systemctl reload ssh || run_step systemctl reload sshd || true
  run_step ufw allow OpenSSH
  run_step ufw allow 80/tcp
  run_step ufw allow 443/tcp
  run_step ufw --force enable
  # BBR
  cat > /etc/sysctl.d/99-bbr.conf <<'EOF'
net.core.default_qdisc = fq
net.ipv4.tcp_congestion_control = bbr
EOF
  run_step sysctl --system >/dev/null
  # Docker (official convenience script)
  if ! command -v docker >/dev/null; then
    curl -fsSL https://get.docker.com | sh
  fi
  run_step systemctl enable --now docker
  # Monitoring + backup scaffolding
  mkdir -p /opt/backup /opt/monitoring
  cat > /opt/monitoring/health.sh <<'EOF'
#!/usr/bin/env bash
# Prints one-line health summary; wire into your monitor of choice.
echo "load=$(cut -d' ' -f1 /proc/loadavg) mem_free_mb=$(free -m | awk '/^Mem:/{print $7}') disk_used=$(df -h / | awk 'NR==2{print $5}')"
EOF
  chmod +x /opt/monitoring/health.sh
  cat > /opt/backup/backup.sh <<'EOF'
#!/usr/bin/env bash
# Template: add your own paths/targets, then schedule with cron.
set -euo pipefail
tar -czf "/opt/backup/backup-$(date +%F).tar.gz" /etc/ssh/sshd_config.d 2>/dev/null || true
find /opt/backup -name 'backup-*.tar.gz' -mtime +14 -delete
EOF
  chmod +x /opt/backup/backup.sh
  echo "done. Review /opt/backup/backup.sh and add your real backup targets."
}

case "$MODE" in
  dry-run) echo "== plan (dry-run, nothing changed) =="; plan ;;
  check)   check ;;
  run)     plan; apply ;;
esac
