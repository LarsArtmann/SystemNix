# What two files say about who may decrypt a secret, read without a key:
# sops encrypts the values and keeps key names, anchors and recipients in the
# clear.
#
# Both parsers live in one place because they must agree with each other. The
# anchor in .sops.yaml names the age recipient of a host, the metadata of an
# encrypted file names the recipients it was encrypted for, and a host
# declares a secret only when the second list contains the first (default.nix
# for the ai-meter client key, forgejo-runner.nix for the registration token).
# The line shapes are the ones sops-recipient-audit reads; if sops changes
# them, everything that depends on it moves together, from here.
let
  # An age recipient as sops prints it: `age1` and 58 characters.
  age = "age1[a-z0-9]+";

  # The first capture group of every line that matches, in file order.
  captures =
    pattern: file:
    map builtins.head (
      builtins.filter (found: found != null) (
        map (line: builtins.match pattern line) (
          builtins.filter builtins.isString (builtins.split "\n" (builtins.readFile file))
        )
      )
    );
in
{
  inherit age captures;

  # The age keys .sops.yaml binds to an anchor, empty until the anchor exists
  # (one: a host has one identity).
  ofAnchor = anchor: file: captures "[[:space:]]*- &${anchor} (${age})" file;

  # The recipients named in a file's `sops:` metadata.
  ofFile = file: captures "[[:space:]]*-?[[:space:]]*recipient:[[:space:]]*(${age})" file;
}
