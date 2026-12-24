# server-bootstrap

**One script to bring a fresh Linux server to a sane baseline: hardening, firewall, BBR, Docker, monitoring and backup scaffolding.**

![CI](https://github.com/tvmmm-com/server-bootstrap/actions/workflows/ci.yml/badge.svg)

```bash
bash bootstrap.sh --dry-run   # print the plan, change nothing
bash bootstrap.sh --check     # read-only: OS, kernel, BBR, Docker, firewall state
sudo bash bootstrap.sh        # apply (asks for confirmation; --yes to skip)
```

## What it does

1. Base tools + unattended security upgrades
2. SSH hardening drop-in: key-only auth, no root password login
   (your existing `authorized_keys` keeps working)
3. Firewall: SSH + 80/443 open, everything else denied
4. BBR congestion control with `fq`, persisted via sysctl
5. Docker Engine + compose plugin, enabled at boot
6. A one-line health script in `/opt/monitoring/`
7. Backup scaffolding in `/opt/backup/` — a template you point at your
   real data and schedule with cron

Safety first: `--dry-run` and `--check` never change the system; a real
run needs root and explicit confirmation. Debian/Ubuntu oriented.

## 中文说明

新服务器一条龙基线：系统加固、防火墙、BBR、Docker、监控和备份脚手架，
一个脚本搞定。`--dry-run` 只看计划，`--check` 只读检查，真执行要 root
并确认。面向 Debian/Ubuntu。

MIT License.
