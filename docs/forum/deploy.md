# Self-hosting the dsh-go forum (optional)

> 2026-10-24. This is a template for self-hosting a forum with Discourse; all configuration files are in `infra/forum/`. If you don't self-host a forum, the app works as usual.
> All values you need to fill in are marked `<<FILL:...>>`; the summary table is at the end.

## 0. File overview

| File | Purpose |
|---|---|
| `infra/forum/containers/app.yml` | Container configuration · standalone mode: Discourse itself uses 80/443 and automatically obtains certificates (3A) |
| `infra/forum/containers/app.reverse-proxy.yml` | Container configuration · reverse proxy mode: nginx / Caddy, etc. on the server already use 80/443 (3B) |
| `infra/forum/settings/site_settings.yml` | Site settings: app login callback, trust levels, anti-spam, login method endpoints, backups |
| `infra/forum/settings/community.yml` | Categories (Announcements, Plugins, Config Sharing, Gameplay, Help, Feedback), tags, login button text |
| `infra/forum/settings/secrets.example.yml` | OAuth / S3 secret template; copy to `secrets.yml` and fill it in (not committed to the repository) |
| `infra/forum/scripts/apply.sh` | Writes the three settings files above into the forum; safe to run repeatedly |
| `infra/forum/scripts/install_theme.sh` | Installs / updates the share-code card theme component |
| `infra/forum/theme-dshgo/` | Theme component: dsh-go share links in posts are displayed as install cards |

## 1. Where to host the server

> The following is our understanding of the relevant regulations at the time of writing; it is not legal advice. Regulations and enforcement practices change; please verify against the latest requirements of your region, hosting provider, and competent authorities.

**Servers in mainland China**
- The website must first complete ICP filing. A forum is an interactive service; individual filings are generally not accepted, and a corporate entity is required (subject to the requirements of the hosting provider and the provincial communications administration).
- The Provisions on the Administration of Internet Forum Community Services require posting users to follow 'real-name in the backend, voluntary in the frontend,' i.e. real-name verification such as a phone number must be completed before posting. Discourse does not have this feature by default.
- The Provisions on Security Assessment of Internet Information Services with Public Opinion Attributes or Social Mobilization Capabilities require a security assessment before the forum goes live, reported to the cyberspace and public security authorities; within 30 days after launch, public security network filing must also be completed.

**Overseas servers**
- No ICP filing is required.
- Access speed and stability from mainland China are not guaranteed. Machines in Hong Kong, Japan, Singapore, etc. with optimized routes such as CN2 GIA provide a better experience, but cost more.
- The operator remains legally responsible for post content.

This configuration is written for overseas servers.

## 2. Preparation

- [ ] **VPS**: Ubuntu 22.04 / 24.04 LTS, 64-bit; at least 2 GB RAM (4 GB is more comfortable), 2 cores, 40 GB disk. Open ports 22, 80, and 443.
- [ ] **Choose a mode**: 80/443 free → standalone mode (3A); a reverse proxy and other sites already exist → reverse proxy mode (3B).
- [ ] **Domain**: use a subdomain, e.g. `forum.example.com`. `<<FILL: Forum domain>>`
- [ ] **DNS**: add an A record `forum → <<FILL: server IPv4>>`. If the server has a usable IPv6 address, add an AAAA record as well.
  - If using Cloudflare: first set it to a gray cloud (DNS only), and consider enabling the proxy only after the certificate is issued. After enabling the proxy, set the SSL mode to Full (strict), and uncomment the line for `cloudflare.template.yml` in `app.yml`.
- [ ] **Email service** (used for registration verification and notifications; VPS providers usually block port 25, so use port 587 or 465):

| Service | Suitable for | Notes |
|---|---|---|
| Amazon SES | Overseas, cheap at high volume | New accounts must first request removal from the sandbox |
| Brevo / Mailgun / Postmark / Resend | Overseas, simple configuration | Free tier or low-cost plans available |
| Alibaba Cloud DirectMail / Tencent Cloud Email | Recipients are mainly QQ and 163 mailboxes | Requires a real-name-verified cloud account; can be used even if the server is overseas |

  Complete SPF and DKIM verification for the sending domain at the provider (add the DNS records provided by the provider), and add a DMARC record as well.
  Required: `<<FILL: SMTP server>>`, `<<FILL: SMTP port>>`, `<<FILL: SMTP username>>`, `<<FILL: SMTP password>>`, `<<FILL: sender address>>`.

## 3. Installation

Run on the server as root. Steps 3.1–3.2 apply to both modes.

```bash
# 3.1 Add 2 GB swap when memory is 2 GB (can skip with 4 GB or more)
fallocate -l 2G /swapfile && chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile
echo '/swapfile swap swap auto 0 0' >> /etc/fstab
sysctl -w vm.swappiness=10 && echo 'vm.swappiness = 10' > /etc/sysctl.d/30-discourse-swap.conf

# 3.2 Docker (skip if already installed), the official Discourse launcher, and this repository's forum configuration
curl -fsSL https://get.docker.com | sh
git clone https://github.com/discourse/discourse_docker.git /var/discourse
git clone <<FILL: dsh-app repository URL>> /opt/dsh-app
```

In both modes, copy the configuration to `/var/discourse/containers/app.yml`. The file name determines the container name; scripts under `scripts/` look for a container named `app` by default. If you use another name, set `DISCOURSE_CONTAINER=<name>` before running the scripts.

### 3A Standalone mode (Discourse itself uses 80/443)

```bash
cp /opt/dsh-app/infra/forum/containers/app.yml /var/discourse/containers/app.yml
chmod 600 /var/discourse/containers/app.yml
nano /var/discourse/containers/app.yml # Replace all <<FILL:...>>
cd /var/discourse &&./launcher rebuild app # About 10 minutes; the HTTPS certificate is automatically issued during this step
```

### 3B Reverse proxy mode (a proxy already on the server uses 80/443)

Discourse provides HTTP only on the local machine; certificates, HTTPS, and the 80→443 redirect are handled by the existing proxy. Differences from standalone mode:

| Item | Standalone mode `app.yml` | Reverse proxy mode `app.reverse-proxy.yml` |
|---|---|---|
| Templates | `web.ssl` + `web.letsencrypt.ssl` | Remove these two and add `web.socketed` (or switch to port mode) |
| `expose` | `80:80`, `443:443` | None (socket); port mode is `127.0.0.1:8080:80` |
| HTTPS flag | Set by the letsencrypt template | Set `DISCOURSE_FORCE_HTTPS: true` manually |
| `volumes` | Same: `/var/discourse/shared/standalone` → `/shared` | Same |

`DISCOURSE_FORCE_HTTPS` corresponds to the site setting `force_https` (default `false`). It determines whether links generated by Discourse, links in emails, and OAuth callback URLs (`OmniAuth.config.full_host` uses `Discourse.base_url`) use https, and adds Secure to login cookies. When TLS is terminated outside, this must be set to `true`; otherwise third-party login will call back to an http URL and fail.

```bash
cp /opt/dsh-app/infra/forum/containers/app.reverse-proxy.yml /var/discourse/containers/app.yml
chmod 600 /var/discourse/containers/app.yml
nano /var/discourse/containers/app.yml # Replace all <<FILL:...>>; adjust db_shared_buffers / UNICORN_WORKERS according to memory
cd /var/discourse && ./launcher rebuild app
ls -l /var/discourse/shared/standalone/nginx.http.sock # socket mode: once this file appears, it is ready
```

**Two connection methods**

| Method | Existing proxy forwards to | When to use |
|---|---|---|
| unix socket (default, officially recommended) | `/var/discourse/shared/standalone/nginx.http.sock` | Proxy runs directly on the host (nginx, Caddy) |
| Local port | `http://127.0.0.1:8080` | Proxy cannot connect to a unix socket (e.g. Traefik), or the proxy is in another container |

To switch to port: in `app.yml`, delete the template line for `web.socketed`, uncomment the two `expose` lines, then rebuild. When the proxy runs in a container, `127.0.0.1` refers to the proxy container itself: either mount `/var/discourse/shared/standalone` into the proxy container and use the socket, or make the proxy container able to access host ports (e.g. `host.docker.internal` / the host bridge IP).

**The existing proxy must**
- Forward `Host`, and include `X-Forwarded-For`, `X-Forwarded-Proto: https`, and `X-Real-IP: <visitor IP>`. nginx inside the container uses `X-Real-IP` to recover the real IP (socket mode trusts `unix:`, port mode trusts the Docker private network; see `run` at the end of `app.reverse-proxy.yml`). If this header is not passed, all visitors are treated as the same IP and rate-limited together.
- Request body limit ≥ the container's `upload_size` (default 10m). The examples below use 20m; if you want to upload backup files through the admin web UI to restore, increase both.
- Timeout ≥ 60 seconds. Discourse real-time updates use HTTP long polling (about once every 25 seconds), not WebSocket; disable proxy buffering so messages arrive immediately.
- Redirect port 80 to https; the proxy issues and renews certificates itself.

**nginx (host)**: `/etc/nginx/sites-available/forum.conf`, then `ln -s` to `sites-enabled`, `nginx -t && systemctl reload nginx`.

```nginx
server {
    listen 80;
    listen [::]:80;
    server_name <<FILL: Forum domain>>;
    return 301 https://$host$request_uri;
}

server {
    listen 443 ssl http2;          # nginx ≥ 1.25.1 can change to listen 443 ssl; + http2 on;
    listen [::]:443 ssl http2;
    server_name <<FILL: Forum domain>>;

    ssl_certificate /etc/letsencrypt/live/<<FILL: Forum domain>>/fullchain.pem;   # If issued with certbot --nginx
    ssl_certificate_key /etc/letsencrypt/live/<<FILL: Forum domain>>/privkey.pem;

    client_max_body_size 20m;

    location / {
        proxy_pass http://unix:/var/discourse/shared/standalone/nginx.http.sock:;
        # Port mode: proxy_pass http://127.0.0.1:8080;
        proxy_set_header Host $http_host;
        proxy_http_version 1.1;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto https;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_buffering off;
        proxy_read_timeout 90s;
        proxy_send_timeout 90s;
    }
}
```

You can first enable only the port 80 server, issue the certificate with `certbot --nginx -d <forum domain>`, and then add the 443 block.

**Caddy (host)**: add a block to the Caddyfile, then `systemctl reload caddy`. Caddy automatically obtains certificates and performs the 80→443 redirect, already includes `X-Forwarded-For` / `X-Forwarded-Proto` / `X-Forwarded-Host` by default, and does not limit request body size by default.

```caddy
<<FILL: Forum domain>> {
    reverse_proxy unix//var/discourse/shared/standalone/nginx.http.sock {
        # Port mode: reverse_proxy 127.0.0.1:8080 {
        header_up X-Real-IP {remote_host}
        flush_interval -1
    }
}
```

**Traefik and other proxies**: use port mode (`127.0.0.1:8080`, or connect the Discourse container to the Docker network where Traefik runs), route to that service; enable HTTP→HTTPS redirect at the entry point, use the proxy's built-in ACME for certificates; Traefik includes `X-Forwarded-*` and `X-Real-Ip` by default. For other proxies, just configure the items in 'The existing proxy must' above.

Example: a temporary domain can use `forum.<IP with hyphens>.sslip.io` (e.g. `forum.38-58-58-219.sslip.io`), which resolves directly to that IP without changing DNS. Before switching to the official domain, see §10 'Changing the domain'.

### Post-install checks

- [ ] Open `https://<forum domain>` in a browser; the page is visible, the certificate is valid, and `http://` redirects to `https://`.
- [ ] In reverse proxy mode, confirm the https flag is in effect: `docker exec app rails runner 'puts SiteSetting.force_https'` outputs `true` (settings locked by environment variables do not appear on the admin settings page).
- [ ] If it doesn't open: `cd /var/discourse &&./launcher logs app`; in reverse proxy mode, also check the proxy's own error log (e.g. `/var/log/nginx/error.log`). A 502 usually means the socket has not been created yet or the path is wrong.

## 4. First administrator

- [ ] Register on the website with an email address from `DISCOURSE_DEVELOPER_EMAILS`, click the verification email, and the account automatically becomes an administrator.
- [ ] If you cannot receive email (SMTP is not configured yet or is misconfigured), create the account from the command line. This command is interactive and requires a person to operate it in a terminal:

```bash
cd /var/discourse && ./launcher enter app
rake admin:create # Enter the email and password as prompted, then choose Y to grant administrator
exit
```

- [ ] After logging in, the site wizard appears; you can skip it directly: the script in step 5 writes the same settings.

## 5. Third-party login: register OAuth applications

All three are optional; if one is not filled in, its login button will not be displayed. Replace `<forum domain>` in callback URLs with your forum domain.

**GitHub**
1. GitHub → Settings → Developer settings → OAuth Apps → New OAuth App.
2. Homepage URL: `https://<forum domain>`.
3. Authorization callback URL: `https://<forum domain>/auth/github/callback`.
4. After creation, generate a Client Secret. Note down `<<FILL: GitHub Client ID>>` and `<<FILL: GitHub Client Secret>>`.

**LINUX DO** (via OpenID Connect)
1. Log in to `https://connect.linux.do` with your LINUX DO account and create a new application connection (the entry name is subject to the page).
2. Callback URL: `https://<forum domain>/auth/oidc/callback`.
3. Note down `<<FILL: LINUX DO Client ID>>` and `<<FILL: LINUX DO Client Secret>>`.

**Gitee**
1. Gitee → Settings → Third-party applications (`https://gitee.com/oauth/applications`) → Create application.
2. Application callback URL: `https://<forum domain>/auth/oauth2_basic/callback`.
3. Select only `user_info` for permissions.
4. Note down `<<FILL: Gitee Client ID>>` and `<<FILL: Gitee Client Secret>>`.

## 6. Write site settings, categories, and tags

```bash
cd /opt/dsh-app/infra/forum/settings
cp secrets.example.yml secrets.yml && chmod 600 secrets.yml
nano secrets.yml # Fill in the Client ID / Secret from step 5
nano site_settings.yml # Replace title, site_description, etc. <<FILL:...>>
sudo /opt/dsh-app/infra/forum/scripts/apply.sh
```

You can also run it before `secrets.yml` exists or while `site_settings.yml` still contains placeholders: placeholder items and login methods without credentials are skipped and print `!`; the rest are written as usual. Run it again once they are filled in.

- [ ] There are no lines starting with `!` in the output (if there are, fix the files as prompted and run again).
- [ ] The login page shows GitHub / LINUX DO / Gitee buttons; try logging in with each.
- [ ] The categories page shows Announcements, Plugins, Config Sharing, Gameplay, Help, and Feedback. The default 'Website Feedback' category on a new site will be renamed to 'Feedback'; delete the 'General' category in the admin panel if you don't need it.
- [ ] If third-party login fails: Admin → Logs → Error Logs. For LINUX DO, you can temporarily set `openid_connect_verbose_logging` to `true`; for Gitee, set `oauth2_debug_auth`, then retry.

The following settings will be written:
- App login: add `dshgo://forum/auth` to `allowed_user_api_auth_redirects`; scopes `read,write,notifications,session_info`; level-0 new users can also log in in the app.
- `dshgo://` links in posts remain clickable (add `dshgo` to `allowed_href_schemes`).
- Default to Chinese and Chinese word segmentation for search. Chinese defaults such as minimum title / post / search term lengths must be written explicitly: when the language is locked by an environment variable, Discourse still calculates these defaults using en (tested in 2026.10); the 'Chinese defaults' section of `site_settings.yml` lists them item by item.
- The 'About' post for a new category is generated according to the site language; writing categories clears the category cache (otherwise the anonymous `/site.json` will still show the old categories for about 30 minutes).
- Trust levels and anti-spam settings for the new community, and daily backups. Each item is commented in `site_settings.yml`.

## 7. Share-code card theme component

```bash
sudo /opt/dsh-app/infra/forum/scripts/install_theme.sh
```

- [ ] Admin → Appearance → Themes → Components → 'dsh-go Share Code Card' → Settings:
  - `download_url`: `<<FILL: dsh-go download page, starts with https>>` (if left empty, the 'Download dsh-go' button is not displayed);
  - `landing_urls`: share-code landing page addresses, default `https://go.chimneys.ai/share/|https://go.dshtui.com/share/|https://ccch1mneyyy.github.io/dsh-go/share/` (new domains first; the old github.io addresses are retained so old links still work). It must match `shareLandingUrl` in `app/lib/share_code/share_link.dart` in the app; when changing domains, change both.
- [ ] Post a test post with a share link, confirm it is displayed as a card, and that 'Install with dsh-go' can launch the app.
- [ ] If you change the component later, rerun the script above to update it.

## 8. App side

- [ ] The forum address constant in dsh-go is `https://<forum domain>` (`forumDefaultBaseUrl` in `app/lib/forum/forum_config.dart`, currently `https://forum.chimneys.ai`; you can also temporarily change it in 'Forum Settings' in the app).
- [ ] Go through this in the app: browse → log in (opens a browser authorization page, returns to the app after confirmation) → post → log out.

## 9. Backups

- [ ] By default, an automatic backup runs once a day, retaining 7 copies, at: `/var/discourse/shared/standalone/backups/default/`.
- [ ] Choose one of two offsite backup methods:
  - Object storage: fill in the S3-related items in `secrets.yml`, set `backup_location: "s3"` in `site_settings.yml`, then run `apply.sh`;
  - Periodically sync the directory above to another machine (e.g. cron + rsync).
- [ ] Restore (after installing the same version of Discourse on a new server, put the backup file in the directory above):

```bash
cd /var/discourse && ./launcher enter app
discourse enable_restore
discourse restore <backup file name>.tar.gz
exit
```

## 10. Upgrades and routine operations

- [ ] Upgrade Discourse: open `https://<forum domain>/admin/upgrade` in a browser and click upgrade; or use the command line `cd /var/discourse && git pull &&./launcher rebuild app` (causes a few minutes of downtime).
- [ ] System updates: `apt update && apt upgrade`, and enable `unattended-upgrades`.
- [ ] After changing `app.yml`, run `./launcher rebuild app`; after changing files under `settings/`, just run `apply.sh` again.
- [ ] If you encounter a spam wave: change `approve_unless_allowed_groups` in `site_settings.yml` to `"1|2|11"` (posts from level-0 users require approval), and run `apply.sh`.
- [ ] Many users report 429 (too many requests): on mainland China mobile networks, many users share an egress IP. You can increase `reqs_per_minute` / `burst_per_minute` for the `web.ratelimited` template in `params` in `app.yml`, then rebuild. In reverse proxy mode, first confirm the proxy passes `X-Real-IP` (§3B); otherwise everyone shares one rate-limit quota.

### Changing the domain (e.g. from a temporary sslip.io domain to the official domain)

1. Point the new domain's DNS to the server; in reverse proxy mode, add the new domain in the existing proxy and issue a certificate for it.
2. Change `DISCOURSE_HOSTNAME` in `app.yml` (change the sending address as well), then `cd /var/discourse &&./launcher rebuild app`.
3. Replace the old address in existing site content:

```bash
cd /var/discourse && ./launcher enter app
discourse remap <old domain> <new domain>
rake posts:rebake
exit
```

4. Change the callback URLs of the three OAuth applications—GitHub / LINUX DO / Gitee—to the new domain.
5. Change the forum address constant in the app (`forumDefaultBaseUrl` in `app/lib/forum/forum_config.dart`) to the new domain.

## 11. Known risks

- **LINUX DO login has not been tested in practice**: the endpoint and scopes are taken from the OIDC discovery document at `connect.linux.do`. Discourse's OIDC plugin checks whether the `sub` returned by the user info endpoint (`/api/user`) matches the ID Token; this cannot be verified before obtaining credentials. If login reports `sub mismatch`, use the fallback below.
- **Fallback**: connect LINUX DO using oauth2-basic. This means the same site cannot also connect Gitee, because oauth2-basic can configure only one service per site. Replace the Gitee section in `site_settings.yml` with:

```yaml
oauth2_authorize_url: "https://connect.linux.do/oauth2/authorize"
oauth2_token_url: "https://connect.linux.do/oauth2/token"
oauth2_user_json_url: "https://connect.linux.do/api/user"
oauth2_json_user_id_path: "id"
oauth2_json_username_path: "username"
oauth2_json_name_path: "name"
oauth2_json_avatar_path: "avatar_url"   # Not verified
oauth2_json_email_path: "email"         # Not verified
oauth2_send_auth_header: true # Use only the Basic header, consistent with the known working integration method
oauth2_send_auth_body: false
oauth2_scope: ""
oauth2_button_title: "LINUX DO"
```

  Change the callback URL accordingly to `/auth/oauth2_basic/callback`, fill the `oauth2_*` entries in `secrets.yml` with the LINUX DO credentials, and leave `openid_connect_*` empty.
- **Gitee email**: Gitee returns only the email address that the user has set as public; for most users this is empty. When it is empty, Discourse asks the user to enter and verify an email address, so SMTP must be available.

## 12. Values you need to provide

| Value | Where to fill it in |
|---|---|
| Forum domain | `app.yml` `DISCOURSE_HOSTNAME`; the app's forum address constant; the three OAuth callback URLs |
| Server IP | DNS A record |
| Administrator email | `app.yml` `DISCOURSE_DEVELOPER_EMAILS` (`LETSENCRYPT_ACCOUNT_EMAIL` can be the same) |
| SMTP server / port / username / password | `app.yml` `DISCOURSE_SMTP_*` |
| Sending address (SPF / DKIM already set up) | `app.yml` `DISCOURSE_NOTIFICATION_EMAIL` |
| Forum name, one-line description, short description, contact email | `site_settings.yml` `title` / `site_description` / `short_site_description` / `contact_email` |
| GitHub Client ID / Secret | `secrets.yml` |
| LINUX DO Client ID / Secret | `secrets.yml` |
| Gitee Client ID / Secret | `secrets.yml` |
| dsh-app repository URL (used to pull configuration on the server) | Step 3.2 |
| dsh-go download page URL | Theme component setting `download_url` |
| Share-code landing page addresses (if changed) | Theme component setting `landing_urls`, and keep consistent with the app's `shareLandingUrl` |
| Optional: S3 access key, region, bucket name, endpoint | `secrets.yml` + `site_settings.yml` `backup_location` |
| Optional: MaxMind account ID / License Key | `app.yml` |
| Optional: entity name, governing law, dispute jurisdiction in the terms of service | `site_settings.yml` `company_name` / `governing_law` / `city_for_disputes` |

## 13. Steps that must be completed manually

Everything the scripts can do is under `scripts/`; the following require accounts or human judgment and must be handed to the site owner during automated deployment:

| Step | Reason |
|---|---|
| Register an SMTP service and add SPF / DKIM / DMARC in DNS | Requires the site owner's account and control over the domain; without SMTP, registration verification emails cannot be sent |
| Register OAuth applications on GitHub, LINUX DO, and Gitee (§5), and fill the credentials into `secrets.yml` | Requires the site owner's own account |
| Fill in the forum name, description, and contact email in `site_settings.yml` | The site owner decides the wording |
| First administrator (§4) | Either receive a verification email or interactively run `rake admin:create` in a terminal |
| Theme component's `download_url` (§7) | The site owner decides the download page URL; fill it in on the admin settings page |
| Reverse proxy mode: existing proxy's site configuration and certificate (§3B) | Depends on the type and configuration method of the existing proxy on the server |
| Switch from a temporary domain to the official domain (§10) | Requires the official domain |
