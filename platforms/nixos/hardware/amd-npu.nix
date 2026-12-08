{
  pkgs,
  nix-amd-npu,
  ...
}:
let
  # Fix XRT build with Boost 1.89.0 - boost_system was removed in 1.87+
  # Use callPackage to override the boost input to the XRT package
  xrt-fixed =
    (pkgs.callPackage (nix-amd-npu + "/pkgs/xrt") {
      boost = pkgs.boost187;
    }).overrideAttrs
      (old: {
        # 2026-10-01 nixpkgs bump: protobuf 36.2 pulls abseil-cpp 20260817 whose
        # headers require C++20 (<compare>: std::partial_ordering et al.); XRT's
        # CMake defaults those TUs (xbtracer's generated .pb.cc) to C++17 and the
        # build dies "'partial_ordering' has not been declared in 'std'".
        cmakeFlags = (old.cmakeFlags or [ ]) ++ [ "-DCMAKE_CXX_STANDARD=20" ];
      });

  # XRT enumerates the NPU only through this shim (libxrt_driver_xdna.so). The
  # upstream module's `package` option is "the XRT package WITH AMDXDNA plugin"
  # (default: xrt-amdxdna); 2026-10-03 to 2026-12-08 it was set to the bare XRT
  # above, so `xrt-smi examine` reported "0 devices found" on a healthy
  # /dev/accel/accel0. The plugin must be built against the same XRT and
  # ABI (version 202610.2.21.21) and live in the same lib dir coreutil scans.
  xrt-plugin-amdxdna =
    (pkgs.callPackage (nix-amd-npu + "/pkgs/xrt-plugin-amdxdna") {
      boost = pkgs.boost187;
      xrt = xrt-fixed;
    }).overrideAttrs
      (old: {
        # amd/xdna-driver publishes a single tag, 2.21.75; the recipe's `rev =
        # version` (202610.2.21.21) is an XRT tag that was never tagged in the
        # driver repo, so the fetch dies "couldn't find remote ref".
        src = old.src.override {
          rev = "2.21.75";
          hash = "sha256-bBiI42bwap6O59MQdIylX7uz+fLUF75RTyNWTJfAFds=";
        };
        cmakeFlags = (old.cmakeFlags or [ ]) ++ [ "-DCMAKE_CXX_STANDARD=20" ];
      });

  # One tree: XRT + plugin under opt/xilinx/xrt. The bin wrappers resolve the
  # loader relative to $0, so every file must be reachable from this one root.
  xrt-amdxdna = pkgs.buildEnv {
    name = "xrt-amdxdna-${xrt-fixed.version}";
    paths = [
      xrt-fixed
      xrt-plugin-amdxdna
    ];
  };
in
{
  # AMD NPU (XDNA) Support for Ryzen AI Max+ 395 (Strix Halo)
  # Requires kernel 6.14+ (7.2.9 current) with built-in amdxdna driver.
  # NOTE 2026-10-12: in-tree amdxdna registers NO hwmon (no NPU temp/power
  # telemetry — see docs/todo/ai-stack.md decision row); upstream amd/xdna-driver
  # has it, gated on amd_pmf sensor support.
  # Provides: XRT runtime, XDNA shim plugin, udev rules, memlock limits

  hardware.amd-npu = {
    enable = true;
    enableDevTools = true;
    memlockLimit = "unlimited";
    package = xrt-amdxdna;
  };
}
