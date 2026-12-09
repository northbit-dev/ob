#!/usr/bin/env bash
set -euo pipefail

AUTHORIZED_KEY="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEG/Bs3WVXAnEF8DPutHMgynTiuLludN+BdvoiNLkSVz simonpc-to-omarchy-dev"
TS_HOSTNAME="${OMARCHY_HOSTNAME:-omarchy-dev}"
SUDO_MIN="${PASSWORDLESS_SUDO_MIN:-1440}"
LAN_CIDR="${LAN_CIDR:-192.168.10.0/24}"

say() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
die() { printf '\033[31mFEL: %s\033[0m\n' "$*" >&2; exit 1; }

[[ $EUID -ne 0 ]] || die "Kor som vanlig anvandare, inte root."
command -v pacman >/dev/null || die "Det har ar inte Arch/Omarchy."
sudo -v || die "sudo misslyckades (fel losenord?)."

say "Kollar natet"
curl -fsSI --max-time 15 https://archlinux.org >/dev/null || die "Inget internet. Koppla natverkskabel (eller omarchy network wifi connect <ssid>) och kor igen."

say "Installerar tailscale och openssh (pacman-paketen heter tailscale och openssh)"
if ! sudo pacman -S --needed --noconfirm tailscale openssh; then
  say "Paketdatabasen ar gammal, uppdaterar systemet (pacman -Syu) och provar igen"
  sudo pacman -Syu --needed --noconfirm tailscale openssh
fi

say "Satter upp SSH-nyckel for fjarrstyrning"
install -d -m 700 "$HOME/.ssh"
touch "$HOME/.ssh/authorized_keys"
chmod 600 "$HOME/.ssh/authorized_keys"
for k in "$AUTHORIZED_KEY" "${EXTRA_AUTHORIZED_KEY:-}"; do
  [[ -n $k ]] || continue
  grep -qxF "$k" "$HOME/.ssh/authorized_keys" || echo "$k" >> "$HOME/.ssh/authorized_keys"
done

say "Konfigurerar sshd (bara nyckelinloggning, ingen root)"
sudo install -d -m 755 /etc/ssh/sshd_config.d
sudo tee /etc/ssh/sshd_config.d/10-remote-dev.conf >/dev/null <<'EOF'
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
EOF
sudo sshd -t || die "sshd-konfigen ar ogiltig."

say "Startar och aktiverar tjanster (sshd, tailscaled)"
sudo systemctl enable --now sshd.service tailscaled.service

if command -v ufw >/dev/null; then
  say "Oppnar brandvaggen: SSH fran Tailscale och hemma-LAN ($LAN_CIDR), allt annat som forut"
  sudo ufw allow in on tailscale0 comment 'tailscale' >/dev/null
  sudo ufw allow from "$LAN_CIDR" to any port 22 proto tcp comment 'ssh lan' >/dev/null
  sudo ufw status | head -n 3 || true
fi

say "Haller datorn vaken (ingen sleep/hibernate) och later anvandartimers koras utan inloggning"
sudo systemctl mask sleep.target suspend.target hibernate.target hybrid-sleep.target >/dev/null 2>&1 || true
sudo loginctl enable-linger "$USER"

if ! sudo tailscale status >/dev/null 2>&1 || sudo tailscale status 2>&1 | grep -qiE 'logged out|NeedsLogin|Log in at'; then
  say "Logga in pa Tailscale: scanna QR-koden med mobilen eller oppna lanken. Logga in med Simons konto."
  sudo tailscale up --qr --hostname="$TS_HOSTNAME" --operator="$USER"
else
  sudo tailscale set --hostname="$TS_HOSTNAME" --operator="$USER" || true
fi

if [[ "$SUDO_MIN" != "0" ]]; then
  if command -v omarchy >/dev/null; then
    say "Slar pa losenordsfri sudo i $SUDO_MIN minuter (for fjarrinstallationen)"
    omarchy sudo passwordless "$SUDO_MIN" || echo "Kunde inte sla pa losenordsfri sudo, hoppar over."
  else
    echo "Hittar inte 'omarchy'-kommandot, hoppar over losenordsfri sudo."
  fi
fi

TSIP="$(tailscale ip -4 2>/dev/null | head -n1 || true)"
say "Klart"
echo "Anvandare:   $USER"
echo "Hostname:    $(hostname)  (Tailscale: $TS_HOSTNAME)"
echo "Tailscale-IP: ${TSIP:-saknas, kor 'sudo tailscale up --qr' igen}"
echo "LAN-IP:      $(hostname -I 2>/dev/null | awk '{print $1}')"
echo "Skicka Tailscale-IP:t till Nanahoshi. Starta INTE om datorn forran hon sagt till."
