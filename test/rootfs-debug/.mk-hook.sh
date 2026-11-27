# sourced by tools/mk-ubuntu-img.sh in the image work dir
rm -f system/.mk-hook.sh system/etc/ssh/sshd_not_to_be_run
# root ssh over USB networking with the builder's own key
if [ -z "$DEBUG_SSH_PUBKEY" ] || [ ! -f "$DEBUG_SSH_PUBKEY" ]; then
	echo "debug overlay: set DEBUG_SSH_PUBKEY to a public key file" >&2
	exit 1
fi
install -d -m 0700 system/root/.ssh
install -m 0600 "$DEBUG_SSH_PUBKEY" system/root/.ssh/authorized_keys
chown -R 0:0 system/root/.ssh
