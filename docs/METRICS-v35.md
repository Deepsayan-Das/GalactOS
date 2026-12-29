# GalactOS v35 measurements

The local image uses Debian 13.7, kernel `6.12.107+deb13-amd64`, Nova `2.0.0-1+galactos35` and Orbit `0.1.0-2+galactos35`. The ISO is 2,582,745,088 bytes. Building the compressed filesystem and mastering the disc took 505 seconds, excluding root filesystem preparation, package builds, copying and testing.

The Windows copy matched the WSL build's SHA-256 digest.

```text
8a2fc66af170d418b616d40793007a65ff31865846617b91f76969734b6773f3  galactos-gui-v35.iso
```

## GalactOS

To reproduce the memory settings used here, set `image` to the ISO path and run these commands from the GalactOS checkout.

```sh
python3 iso/boot-test.py "$image" bios --memory 1536
python3 iso/boot-test.py "$image" uefi --install --memory 1792
```

These measurements come from QEMU/KVM under Ubuntu WSL with two virtual CPUs, no network and the serial debug boot entry. The guest runs `galactos-metrics` after serial login. The values describe these VMs only. The runs used different guest memory allocations and host loads.

| Measurement | BIOS | UEFI | UEFI repeat |
| --- | ---: | ---: | ---: |
| Configured memory | 1,536 MiB | 1,792 MiB | 1,792 MiB |
| Wall time to serial login | 42.93 s | 95.0 s | 68.3 s |
| Guest LightDM activation | 16.77 s | 23.24 s | 27.40 s |
| Guest graphical target activation | 16.79 s | 23.24 s | 27.40 s |
| Memory used at sample | 303.1 MiB | 307.5 MiB | 352.6 MiB |
| Swap used | 0 | 0 | 0 |
| Developer tool checks | Passed | Passed | Passed |

Wall time includes firmware and bootloader time. Systemd activation uses guest monotonic time and does not measure an interactive desktop login. Memory used is total minus available. See [test instructions](BUILD.md#automated-boot-and-installation-tests).

### UEFI installation

A third UEFI run reached serial login in 67.3 s. The graphical target activated at 25.77 s and memory use was 307.0 MiB. The installer took approximately 773 s from launch to the reboot prompt on a blank 20 GiB virtual disk.

The live guest refused a read-only remount after installation. Offline read-only inspection of the saved disk confirmed the EFI loader, GRUB kernel entry, test account and root and EFI entries in fstab. Nova and Orbit's `repl.py` matched the staged files byte for byte. The test driver now allows a normal mount on the disposable disk as a fallback. That fallback has not been rerun end to end. Booting from the installed disk and physical hardware testing remain unverified.

## Orbit

### Post-v35 retrieval comparison

On 4,163 chunks from 297 files, the exact file-and-symbol Hit@3 results were **16/32 for BM25, 17/32 for dense and 18/32 for hybrid RRF**. Hybrid recovered three BM25 misses and dropped one hit. It found eight of twelve failure targets and only two of twelve paraphrased targets. On eleven historical commit subjects, BM25 and hybrid tied at ten hits. Median warm search estimates were 14.66, 78.24 and 94.05 ms respectively for BM25, dense and hybrid on Windows with local nomic-embed-text. The comparison isolates ranking and omits ChromaDB and answer generation. See page 17 of the [interview guide](GalactOS-Interview-Guide.pdf).

### Original v35 keyword baseline

The benchmark indexed 343 chunks in 47 Python source files and ran 25 repository questions using local BM25. The Debian measurement used the installed Orbit package and its virtual environment in the prepared filesystem. The Windows measurement used the source checkout. Each run measured one index build and one pass over the same questions.

| Measurement | Packaged Debian | Windows checkout |
| --- | ---: | ---: |
| Build index | 465.13 ms | 327.31 ms |
| Median search | 0.674 ms | 1.302 ms |
| 95th percentile search | 1.123 ms | 3.655 ms |
| Expected file or symbol in top three | 25/25 | 25/25 |
| Mean reciprocal rank at three | 0.94 | 0.94 |

The evaluator accepts a matching file or symbol. It does not measure generated answer quality, vector search or model latency. Run `python tests/benchmark_local.py` from the Orbit repository to repeat the offline benchmark. Use `/metrics` inside Orbit for live session measurements.

## Nova companion measurements after v35

Nova c8273e8 includes snapshots and cleanup added after this image was built. These results came from a separate Linux binary in Ubuntu WSL, with four logical CPUs, a Linux-only PATH and a warm filesystem. Each operation used 51 timed rounds and 11 separate peak RSS samples after warmup.

| Operation | Median | P95 | Median peak RSS |
| --- | ---: | ---: | ---: |
| Version command | 2.21 ms | 4.82 ms | 5.34 MiB |
| Detect a Go module | 2.33 ms | 4.93 ms | 5.75 MiB |
| Onboard without external dependencies | 5.82 ms | 13.10 ms | 8.92 MiB |
| Scaffold a Go CLI without Git | 4.86 ms | 8.70 ms | 6.00 MiB |
| Snapshot 100 files plus .gitignore | 19.62 ms | 30.64 ms | 5.62 MiB |
| Delete 100 ignored cache files | 8.01 ms | 13.19 ms | 5.75 MiB |

The [Nova suite and raw samples](https://github.com/Deepsayan-Das/nova/tree/main/benchmarks) include Git and Podman comparisons, CPU time, Go allocations, build costs and WSL path sensitivity. See pages 18–19 of the [interview guide](GalactOS-Interview-Guide.pdf) for interpretation.

## Integration

All 142 Orbit tests passed on Windows and with the packaged Debian Python environment. The offline Node fixture had no external dependencies. Nova created the metadata, reported the missing environment key, generated a lockfile, started the fixture and ran its tests. Orbit read the resulting metadata and reported the Node language, npm package manager and Nova launcher. The project doctor reported warnings in this minimal fixture. No cloud provider, external dependency download or real user repository was required for that run.
