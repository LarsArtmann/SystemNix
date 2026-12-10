{
  ytShortsBlocker = {
    id = "ckagfhpboagdopichicnebandlofghbc";
    updateUrl = "https://clients2.google.com/service/update2/crx";
  };

  # The managed policy KeePassXC-Browser reads (its chrome.storage.managed key
  # "settings"), for every platform Helium runs on. A managed policy replaces
  # ALL of the extension's local settings, so any later customization is
  # declared here too. passkeysFallback hands the ceremony to Helium's native
  # flow when KeePassXC fails or is cancelled. Linux renders it under
  # "3rdparty".extensions.<id>.settings in /etc/chromium/policies/managed;
  # macOS into the managed-preference plist for <bundle id>.extensions.<id>.
  # flake/parts/checks/browser-policy-guards.nix pins that the two agree.
  keePassXcBrowserSettings = {
    passkeys = true;
    passkeysFallback = true;
  };
}
