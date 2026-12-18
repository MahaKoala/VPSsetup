# Secrets

`just bootstrap <hostname> <ssh-target>` creates `secrets/<hostname>.json`.

The file is encrypted to your age key and the VPS host key. It is safe to commit the encrypted file. Do not commit the age private key.

Optional JSON entries:

- `tailscale-auth-key` when `tailscale.enable` is true
- `cloudflared-<tunnel-uuid>.json` when Cloudflare Tunnel is enabled

A checkout without this file still evaluates. Services that need a secret refuse to build until the file exists.
