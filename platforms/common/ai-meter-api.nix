# The LAN door of the ai-meter proxy: a contract between the host that
# serves it and the hosts that call it from elsewhere.
#
# evo-x2 serves the door (modules/nixos/services/ai-meter.nix,
# services.ai-meter.lanApi.enable): Caddy in front of the loopback proxy,
# HTTPS under the dnsblockd CA, reachable from the LAN only. A client on
# ANOTHER host cannot read the server's module (broadwell imports no service
# module of evo-x2's catalogue), so the name lives here, where both sides
# import it from: a rename in this file moves the vHost and every client URL
# together. platforms/common/dns-local.nix must carry the name too (the
# registry asserts it on evo-x2, tests/test-broadwell-config.nix pins it for
# this file).
#
# The proxy's paths are part of the contract as well: /health answers
# without a key, and /v1/<upstream>/ is the metered route of one provider,
# authenticated by the client's own key.
{
  subdomain = "ai-meter-api";

  # The door's base URL under a host's networking.domain, without a slash.
  url = domain: "https://ai-meter-api.${domain}";

  healthPath = "/health";

  # The route of one provider behind the door: zai, gemini, ...
  upstreamPath = upstream: "/v1/${upstream}";
}
