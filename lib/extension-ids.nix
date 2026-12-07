# Browser extension ids the tree must spell in more than one place.
#
# One constant per extension so the consumers cannot drift: the managed
# policy under "3rdparty".extensions, the force-install list and the
# native-messaging manifest all key on the same id (a mismatch is silent:
# the policy lands under an id no installed extension carries).
{
  keePassXcBrowser = "oboonakemofpalcgghocfoadofidjkkk";
}
