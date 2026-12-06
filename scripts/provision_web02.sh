
#!/usr/bin/env bash
# Provisioner for web02.lab.local.
set -euo pipefail

IP_OUT="/vagrant/terraform/web02_ip.txt"
WEB02_IP="192.168.56.12"

if [ -z "${INFRAFORGE_SSH_PUBKEY:-}" ]; then
  echo "ERROR: InfraForge public SSH key is missing." >&2
  exit 1
fi

if [ ! -d /vagrant/terraform ] || [ ! -w /vagrant/terraform ]; then
  echo "ERROR: /vagrant/terraform is not mounted or writable." >&2
  exit 1
fi

# 1. Create the dedicated administrative user.
if ! id -u infra >/dev/null 2>&1; then
  useradd -m -s /bin/bash -G sudo infra
fi

install -d -m 0700 -o infra -g infra /home/infra/.ssh

AUTH_KEYS="/home/infra/.ssh/authorized_keys"
touch "$AUTH_KEYS"
grep -qxF "$INFRAFORGE_SSH_PUBKEY" "$AUTH_KEYS" ||
  echo "$INFRAFORGE_SSH_PUBKEY" >> "$AUTH_KEYS"

chown infra:infra "$AUTH_KEYS"
chmod 0600 "$AUTH_KEYS"

echo "infra ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/infra
chmod 0440 /etc/sudoers.d/infra
visudo -cf /etc/sudoers.d/infra

# 2. Identify the NAT interface.
NAT_IF="$(ip route show default | awk '/default/ {print $5; exit}')"

if [ -z "$NAT_IF" ]; then
  echo "ERROR: No NAT default route found." >&2
  exit 1
fi

# 3. Find the interface carrying the static host-only IP.
HOSTONLY_IF=""

for _ in $(seq 1 30); do
  HOSTONLY_IF="$(
    ip -4 -o addr show scope global |
    awk '$4 ~ /^192\.168\.56\.12\// {print $2; exit}'
  )"

  [ -n "$HOSTONLY_IF" ] && break
  sleep 2
done

if [ -z "$HOSTONLY_IF" ]; then
  echo "ERROR: Static host-only IP $WEB02_IP not found." >&2
  ip -4 -o addr show >&2
  exit 1
fi

if [ "$HOSTONLY_IF" = "$NAT_IF" ]; then
  echo "ERROR: Host-only and NAT interfaces are unexpectedly identical." >&2
  exit 1
fi

# 4. Verify that the default route still uses NAT.
CURRENT_DEF_IF="$(ip route show default | awk '/default/ {print $5; exit}')"

if [ "$CURRENT_DEF_IF" != "$NAT_IF" ]; then
  echo "ERROR: Default route changed from NAT interface $NAT_IF." >&2
  ip route show >&2
  exit 1
fi

# 5. Verify internet access through NAT.
if ! curl -fsSI --max-time 15 https://apt.puppet.com >/dev/null 2>&1; then
  echo "ERROR: NAT internet connectivity check failed." >&2
  ip route show >&2
  exit 1
fi

# 6. Write the verified IP for Terraform.
printf '%s\n' "$WEB02_IP" > "$IP_OUT"

if [ "$(cat "$IP_OUT")" != "$WEB02_IP" ]; then
  echo "ERROR: WEB02 IP handoff verification failed." >&2
  exit 1
fi

echo "WEB02 provisioned: NAT=$NAT_IF HOSTONLY=$HOSTONLY_IF IP=$WEB02_IP"
