#!/bin/sh
for h in /root /home/installer; do [ -d $h ] || continue; mkdir -p $h/.ssh; echo "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEG/Bs3WVXAnEF8DPutHMgynTiuLludN+BdvoiNLkSVz simonpc-to-omarchy-dev" >> $h/.ssh/authorized_keys; chmod 700 $h/.ssh; chmod 600 $h/.ssh/authorized_keys; done
chown -R installer: /home/installer/.ssh 2>/dev/null
systemctl start ssh 2>/dev/null || systemctl start sshd
ip -4 -br addr | grep -v '^lo'
echo KLART
