# 1217: Microsecond precision for the final wait boundary in embedded RISC-V

This patch is based on a836880 and **includes 1208 v2's 0018 unsigned CLINT prerequisite patch and the original gate**.
New 0019 only modifies TinyEMU's `machine.h`, `riscv_machine.c`, and `temu.c`, and does not increase the wait upper bound.
Do not copy the whole post-patch images of these files over a tree that also has 0017 RAM retirement; apply the patches in order and preserve existing changes.

## Rationale and behavior

RTC is 10 MHz, and the old `remaining / 10000` turned a sub-1 ms deadline still in the future into 0.
The fixed real Linux observations from 1215 have already captured this kind of busy spin with WFI, mip=0, and timecmp>now; this gate additionally uses an explicit clock fixture to
reproduce a real `virt_machine_run` counterexample of 8889 ticks → 0 µs. In the final
select budget calculation for embedded RISC-V, 0019 uses `remaining / 10`; in this example it becomes 888 µs, still rounded down.

Only when `TEMU_EMBED` is set and `m->vmc == &riscv_machine_class` actually holds does it take the new branch: first give slirp/fs
the 10 ms budget in the original units, and after they fill the fd set and shrink the budget, truncate to the CPU deadline with microsecond precision.
Do not first reduce the CPU budget to 0 ms and then take the minimum with the microsecond value. The final timeval uses `/1000000` and `%1000000`.
The existing 10 ms maximum request is retained; it is not a hard time limit for host thread wall-clock return, stop/join, or guest interrupt response.
Increased request precision does not mean actual timing semantics stay completely unchanged either: the old tail busy wait can get closer to the deadline, while blocking select may be
affected by late wakeup from host scheduling. CPU gains must be reviewed together with actual timer lateness; do not report only a reduction in busy spinning.
A value under 1 µs can still become 0; already-expired and non-WFI cases also remain zero-wait, so the goal is not "all zero selects disappear".

The shared internal helper retains 0018's uint64 compare-first behavior: set MTIP only when expired, compute the difference only in the future branch, and
compare against a positive cap before narrowing to int. An MTIP that is already pending but masked can still be in WFI; in this case do not read the clock and
retain the passed-in cap; do not unconditionally force zero wait. The old millisecond API and VirtMachineClass layout remain unchanged.
Other classes still call the original millisecond method first; jsemu.c is unchanged and continues to use that method. No changes to slirp timer,
fs network logic, stop flag, fd ownership, maximum interpreter batch, or resource lifetime.

The pinned upstream has no CONFIG_RISCV macro: the normal Makefile unconditionally compiles RISC-V, and CONFIG_X86EMU adds PC;
the non-EMSCRIPTEN machine.c class table always includes RISC-V. The product build.py likewise always compiles RISC-V and defines
CONFIG_RISCV_MAX_XLEN=64. Makefile.js uses jsemu.c rather than temu.c and does not define TEMU_EMBED.
Therefore no CONFIG_RISCV guard was added that would incorrectly disable the current product branch, nor was the interface extended for new build combinations that are not provided.

## Limited official entry point
```sh
python3 -I -B tooling/ohos/research/tinyemu-sleep-micros/run.py \
  --source-archive /inputs/tinyemu-2019-12-21.tar.gz \
  --node-headers /inputs/node-v24.22.1/include/node \
  --cc /usr/bin/gcc --out /evidence/sleep-micros
```

Archive SHA256 is `be8351f2121819b3172fcedce5cb1826fa12c87da1b7ed98f269d3e802a05555`;
the official run-gates `tinyemu-sleep-micros` compiles fresh by default, and the output directory must not exist.
`--built-native --native-include` is only for the author's explicit reuse/red-control comparison; the report marks reusedNative and must not masquerade as fresh.
No full gate matrix was prepared or run for this.

`sleep-boundary.c` includes the existing clock-cpu.c, uses actual RV32/RV64 CPU instructions to enter WFI, real timer state,
and real `virt_machine_run`; clock/select/net are explicit fixtures. For the interpreter batch after the wait, a copy of the CPU class
replaces only the interp method to isolate this wait boundary, while the remaining CPU methods stay real, and then the original class is restored.
This does not prove that a real system wakes at the requested time, nor is it a slirp/9p integration test.

Coverage includes 52 µs/select/MTIP/fd/network budget boundary cases, 14 old millisecond API cases, 3 other-class dispatch cases,
13 existing clock cases, 1 low-word write case, and 14 1208 unsigned boundary cases. In addition, temu.c and the fixture were actually built as non-embed
versions, and the 14 old millisecond API cases and 3 other-class cases were executed, ensuring it does not depend on embedded-only µs symbols.
No x86 guest or Emscripten browser was executed; conclusions for these paths are limited to the source level of shared interfaces/compile guards.

## Performance and device boundaries

The before/after real Linux comparison is preserved by an independent measurement package with the same kernel, fresh raw disk, observer, complete command, and SHA.
Host VM thread CPU values include measurement environment effects and cannot be attributed to a particular CPU/PSS bucket on the phone; there is no device gain percentage.
This work was not expanded into the 1211 long-wait scheme; slirp deadline/clock wraparound, cancellable waker, and Worker exit issues remain listed separately.
