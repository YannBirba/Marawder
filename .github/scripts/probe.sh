#!/bin/sh
# Temporary: runs one probe with a debugger on the emulator. usage: probe.sh NAME
pid=$(pgrep -f 'qemu-system.*-avd test' | head -1)
sudo gdb -p "$pid" -batch -ex 'handle all nostop noprint pass' \
  -ex 'handle SIGSEGV SIGABRT SIGBUS SIGFPE stop print' -ex 'catch syscall exit_group' \
  -ex continue -ex 'bt 40' -ex 'info registers rip' -ex 'x/6i $rip' > /tmp/gdb.txt 2>&1 &
sleep 5
timeout 600 flutter test integration_test/probe_test.dart -d emulator-5554 --dart-define=PROBE="$1" $2
status=$?
sleep 5
exit $status
