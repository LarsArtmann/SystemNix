# bench/bench-watchdog.sh against a real systemd, started the way bench/README.md
# starts it: a transient system unit, with the PATH units get, outside the
# benchmark's cgroup. tests/bench-watchdog-test.sh --system runs it in the VM:
# it waits for the run, leaves a board with memory to spare alone, survives a
# shortage that ends before its third reading, kills the run's whole cgroup
# when memory and swap are low for three readings, and ends by itself.
{ pkgs }:
pkgs.testers.runNixOSTest {
  name = "bench-watchdog";

  nodes.machine = { ... }: { };

  testScript = ''
    machine.start()
    machine.wait_for_unit("multi-user.target")
    # The VM holds the two files as store paths of their own: the test names the
    # watchdog instead of looking for it beside itself.
    machine.succeed("test -f ${../bench/bench-watchdog.sh}")
    print(machine.succeed("watchdog=${../bench/bench-watchdog.sh} bash ${./bench-watchdog-test.sh} --system"))
  '';
}
