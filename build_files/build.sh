#!/bin/bash

set -euo pipefail

### Install packages
## Fedora IoT is a minimal image, so the shared tools every appliance needs are
## installed here. Keep this list small and broadly useful; appliance-specific
## packages belong in the image that derives from this one.
dnf5 -y --refresh install \
    neovim \
    tmux

### Clean up package manager state
## dnf writes into /var; those paths should only be populated at runtime, and
## leaving them behind makes `bootc container lint` complain.
rm -rf /var/lib/dnf /var/lib/logrotate /run/dnf

### Enable services
## podman.socket lets the host use the container API without starting a daemon
## on every boot. Add appliance services in the derived image instead.
systemctl enable podman.socket

### Enable automatic OS updates
## bootc-fetch-apply-updates.timer runs `bootc upgrade --apply`, which stages a
## new image and reboots into it. The stock timer checks every 8 hours, which
## would reboot an appliance at arbitrary times, so move it to a maintenance
## window and keep the daily cadence.
systemctl enable bootc-fetch-apply-updates.timer

mkdir -p /etc/systemd/system/bootc-fetch-apply-updates.timer.d
cat > /etc/systemd/system/bootc-fetch-apply-updates.timer.d/50-maintenance-window.conf <<'EOF'
[Timer]
OnBootSec=
OnUnitInactiveSec=
OnCalendar=*-*-* 04:00:00
RandomizedDelaySec=30min
EOF

### Copy the contents of system_files/ of the git repo to /
## This runs after package installation so project files win over package defaults.
cp -avf /ctx/system_files/. /
