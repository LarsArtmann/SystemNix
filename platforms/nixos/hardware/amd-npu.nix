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
        # The shim must be the SAME release as XRT: amd/xdna-driver 2.21.75 (the
        # only tag that repo still publishes) does not compile against XRT
        # 202610.2.21.21 headers (renamed hardware_type / health_data types), and
        # the recipe's own `rev = version` tag was deleted upstream. The XRT
        # release archive bundles the matching xdna/xdna-driver tree.
        src = pkgs.fetchurl {
          url = "https://github.com/Xilinx/XRT/releases/download/${xrt-fixed.version}/XRT-${xrt-fixed.version}.tar.gz";
          hash = "sha256-SWs+Mut/wVh4pD9uQ0Y+VJv3zMIN8mNR+gki99YUUyQ=";
        };
        sourceRoot = "xdna/xdna-driver";
        # gcc 16 rejects the C++20 scoped-enum spelling in some shim TUs
        postPatch = (old.postPatch or "") + ''
          for f in $(grep -rl 'std::memory_order::memory_order_' src); do
            substituteInPlace "$f" \
              --replace-quiet 'std::memory_order::memory_order_seq_cst' 'std::memory_order_seq_cst' \
              --replace-quiet 'std::memory_order::memory_order_acquire' 'std::memory_order_acquire' \
              --replace-quiet 'std::memory_order::memory_order_release' 'std::memory_order_release' \
              --replace-quiet 'std::memory_order::memory_order_relaxed' 'std::memory_order_relaxed'
          done
          ! grep -r 'std::memory_order::' src
        '';
        cmakeFlags = (old.cmakeFlags or [ ]) ++ [ "-DCMAKE_CXX_STANDARD=20" ];
      });

  # One tree: XRT + plugin under opt/xilinx/xrt. XRT lists driver plugins from
  # the lib dir of the shim it loaded, and the bin wrappers' setup.sh pins
  # XILINX_XRT to `readlink -f` of the LOADER script, so any symlink-farm
  # overlay (buildEnv, cp -rs) resolves back to the plugin-less XRT and finds
  # nothing. This tree is real copies, so every readlink lands inside it.
  xrt-amdxdna =
    pkgs.runCommand "xrt-amdxdna-${xrt-fixed.version}"
      {
        passthru = {
          inherit xrt-fixed xrt-plugin-amdxdna;
        };
      }
      ''
        cp -rL ${xrt-fixed}/. $out/
        chmod -R u+w $out
        test -x $out/bin/xrt-smi
        test -x $out/bin/unwrapped/loader
        for dir in $out/lib $out/opt/xilinx/xrt/lib; do
          for lib in ${xrt-plugin-amdxdna}/opt/xilinx/xrt/lib/libxrt_driver_xdna.so*; do
            ln -s "$lib" "$dir/"
          done
          # <root>/lib is the dir XRT lists (XRT_LIB_DIR = lib); keep both in step
          test -e "$dir/libxrt_driver_xdna.so.2"
          test -e "$dir/libxrt_coreutil.so.2"
        done
      '';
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
    # Explicit pin (bank-sync pattern): the upstream option default is
    # `pkgs.amdxdna-firmware or self.packages.${pkgs.system}.amdxdna-firmware`
    # — nixpkgs ships no amdxdna-firmware, so on the out-of-tree-driver path
    # (kernel < 7.0) the fallback forces the deprecated pkgs.system alias and
    # would emit the renamed warning. Same derivation the fallback resolves;
    # this only stops the alias read.
    firmwarePackage = nix-amd-npu.packages.${pkgs.stdenv.hostPlatform.system}.amdxdna-firmware;
  };
}
