# Runbook: docs/services/oauth2-proxy.md
# oauth2-proxy: forward-auth bridge between Caddy and Pocket ID
_: {
  flake.nixosModules.oauth2-proxy =
    {
      config,
      options,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.services.oauth2-proxy-config;
      inherit (config.networking) domain;
      # Guard symmetry with caddy.nix (status report e5, 2026-09-30):
      # hosts without the networking.local option set (VM tests) keep
      # single-domain behavior instead of failing eval on a hard reference.
      cloudDomain =
        if builtins.hasAttr "local" options.networking && options.networking.local ? cloudDomain then
          config.networking.local.cloudDomain
        else
          null;
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        onFailure
        serviceTypes
        mkSecretCheck
        mkOidcGate
        ports
        ;
      proxyPort = cfg.port;

      provisionEnabled = config.services.pocket-id-config.provision.enable;
      clientSecretPath =
        if provisionEnabled then
          "${config.services.pocket-id.dataDir}/client-secrets/oauth2-proxy"
        else
          config.sops.secrets.oauth2_proxy_client_secret.path;

      checkCookieSecret = mkSecretCheck pkgs {
        name = "oauth2-proxy-cookie-secret";
        secretPath = config.sops.secrets.oauth2_proxy_cookie_secret.path;
        message = "oauth2-proxy: cookie_secret file not found: ${config.sops.secrets.oauth2_proxy_cookie_secret.path}";
        extraCheck = ''
          len=$(base64 -d < "$secret_path" | wc -c)
          if [ "$len" -ne 16 ] && [ "$len" -ne 24 ] && [ "$len" -ne 32 ]; then
            echo "oauth2-proxy: cookie_secret must be 16, 24, or 32 bytes (base64-decoded), got $len" >&2
            exit 1
          fi
        '';
      };
      # Start-time check of the client secret. oauth2-proxy reads its client
      # secret file with os.ReadFile at use time and sends the bytes as they
      # are, and systemd hands a LoadCredential the file's bytes as they
      # are. A trailing whitespace byte (the newline the Pocket ID
      # provisioner wrote until 2026-12-23) is sent as part of the secret:
      # Pocket ID compares the bcrypt hash of the exact bytes, answers
      # invalid_client at the token exchange, and every client outside the
      # LAN lands on the forward-auth error page while the unit is healthy.
      # The unit refuses to start on such a credential instead. It runs in
      # the sandbox as the service user, on the credential copy the process
      # reads. The body lives in scripts/, so the selftest runs the REAL
      # artifact (the same rule as the Pocket ID provisioner's guard).
      checkClientSecret = pkgs.writeShellApplication {
        name = "oauth2-proxy-client-secret-guard";
        runtimeInputs = [ pkgs.coreutils ];
        text = builtins.readFile ../../../scripts/oauth2-proxy-client-secret-guard.sh;
      };
    in
    {
      options.services.oauth2-proxy-config = {
        enable = lib.mkEnableOption "oauth2-proxy forward-auth with SystemNix configuration";
        port = serviceTypes.servicePort ports.oauth2-proxy "Port for oauth2-proxy";
      };

      config = lib.mkIf cfg.enable {
        services.oauth2-proxy = {
          enable = true;
          provider = "oidc";
          oidcIssuerUrl = "https://auth.${domain}";
          clientID = "oauth2-proxy";
          clientSecretFile = clientSecretPath;
          redirectURL = "https://auth.${domain}/oauth2/callback";
          httpAddress = "http://127.0.0.1:${toString proxyPort}";
          scope = "openid profile email";
          reverseProxy = true;
          trustedProxyIP = [ "127.0.0.1" ];
          setXauthrequest = true;
          email.domains = [ "*" ];
          cookie = {
            domain = ".${domain}";
            secure = true;
            secretFile = config.sops.secrets.oauth2_proxy_cookie_secret.path;
          };
          extraConfig = {
            skip-provider-button = true;
            # PKCE (Proof Key for Code Exchange) — prevents authorization code
            # interception attacks. Pocket ID supports S256 (SHA-256 hash method).
            # Immich and Monitor365 already use PKCE with Pocket ID successfully.
            code-challenge-method = "S256";
            # Allow post-login redirect back to any *.home.lan service protected
            # by this oauth2-proxy instance. Without this, the OIDC callback
            # succeeds but the final redirect to the original vHost is rejected
            # with "domain / port not in whitelist" and the user sees a 500.
            # The cloud entry covers split-horizon aliases of the same
            # services (*.larsartmann.cloud, brainstorming 2026-09-30).
            whitelist-domain = [ ".${domain}" ] ++ lib.optional (cloudDomain != null) ".${cloudDomain}";
          };
        };

        systemd.services.oauth2-proxy =
          let
            oidcGate = mkOidcGate {
              inherit pkgs domain;
              serviceName = "oauth2-proxy";
              includeProvision = provisionEnabled;
            };
          in
          {
            inherit onFailure;
            # late-applications (2026-10-26 ordering-cycle class fix; mkForce
            # over the nixpkgs oauth2-proxy module's multi-user default).
            wantedBy = lib.mkForce [ "late-applications.target" ];
            # Restart when provision runs: oauth2-proxy loads the client secret
            # via systemd LoadCredential at start time. If provision regenerates
            # the secret (e.g. after desync recovery), oauth2-proxy must restart
            # to pick up the new credential.
            partOf = lib.optional provisionEnabled "pocket-id-provision.service";
            inherit (oidcGate) after;
            inherit (oidcGate) wants;
            unitConfig = {
              StartLimitBurst = lib.mkForce 10;
              StartLimitIntervalSec = lib.mkForce 300;
            };
            serviceConfig = lib.mkMerge [
              (harden { })
              (serviceDefaults { })
              {
                ExecStartPre = [
                  "+${lib.getExe checkCookieSecret}"
                  # In the sandbox, as the service user: it reads the
                  # credential copy the process reads (no `+` prefix).
                  (lib.getExe checkClientSecret)
                ]
                ++ oidcGate.serviceConfig.ExecStartPre;
                # Must exceed the 300s OIDC gate budget (slow-boot dnsblockd)
                TimeoutStartSec = "6min";
                ExecStartPost = "${lib.getExe pkgs.curl} -sf --max-time 3 --retry 30 --retry-delay 1 --retry-all-errors http://127.0.0.1:${toString proxyPort}/ping";
              }
            ];
            # Explicit CA bundle path for Go's crypto/tls on NixOS.
            # /etc/ssl/certs/ca-certificates.crt is the NixOS-merged bundle that
            # includes both the Mozilla roots and the dnsblockd-CA from
            # security.pki.certificates.  Without SSL_CERT_FILE, some Go binaries
            # on NixOS silently fail to find the system cert pool, causing
            # token-exchange 500 errors against TLS-terminated upstreams.
            environment.SSL_CERT_FILE = "/etc/ssl/certs/ca-certificates.crt";
          };
      };
    };
}
