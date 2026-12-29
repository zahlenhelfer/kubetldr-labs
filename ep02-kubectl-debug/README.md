# EP02 — `kubectl debug`: no hatch for attackers, a docking port for you

The pod runs a small Go app on a distroless image: no shell, no package manager. `kubectl exec` fails, and that is on purpose. This lab docks a debug container next to the app instead.

- Short: <!-- TODO: YouTube link (release Tue 2027-01-12) -->
- Blog post: https://kubetldr.com/2027/01/kubectl-debug-container-without-shell/ (from 2027-01-12)

## What the lab shows

| Step | What you will see |
|---|---|
| 1 | `kubectl exec` fails: `exec: "sh": executable file not found in $PATH` |
| 2 | `kubectl debug --target=app --profile=general`: the app is PID 1, its files are under `/proc/1/root`, `RESTARTS 0` |
| 3 | the same with `--profile=baseline`: processes yes, files `Permission denied`, although you are root |
| 4 | `--profile=restricted --custom=debug-as-app.yaml`: same user as the app, no capabilities, and the files are readable |
| 5 | in a namespace that enforces Pod Security `baseline`, the `general` profile is rejected and `baseline` is admitted |
| 6 | `--copy-to=web-debug`: a second pod without labels, the original is untouched |
| 7 | all debug containers are still listed in the pod spec |

The steps live in [`steps.sh`](steps.sh) and are the same for both cluster variants. Every step checks its result and stops if it differs. The debug containers run one command and exit. By hand, use `-it` and look around yourself:

```bash
kubectl debug -it web --image=busybox:1.37 --target=app --profile=general
/ # ps -o pid,user,args
/ # ls /proc/1/root/
```

Checked with kubectl v1.37.4 on kind (Kubernetes v1.37.0 and v1.38.0) and on k3s v1.37.0+k3s1 running in a container. <!-- TODO: k3s-lab.sh on a fresh VM, including the k3s install -->

## kind variant

Requirements: [kind](https://kind.sigs.k8s.io/), `kubectl`, Docker (it also builds the app image).

```bash
./lab.sh                                 # creates kind cluster "kubectl-debug" if missing
kind delete cluster --name kubectl-debug # clean up
```

## k3s variant

A single-node [k3s](https://docs.k3s.io/) cluster. Needs Linux (a VM on macOS), `sudo`, `curl`, Docker to build the app image, and `kubectl` installed **before** k3s ([install kubectl](https://kubernetes.io/docs/tasks/tools/install-kubectl-linux/)).

```bash
./k3s-lab.sh        # installs k3s if missing, waits for the node, runs the steps
./k3s-cleanup.sh    # removes k3s again
```

kubectl runs as root with the k3s admin kubeconfig `/etc/rancher/k3s/k3s.yaml` (`system:masters`). Use it on the node only and never copy it.

## Good to know

- **The default profile depends on your kubectl.** `general` since 1.36, `legacy` before. `legacy` adds no `SYS_PTRACE`, so `/proc/1/root` is denied. The lab always sets `--profile`.
- **Why the same user is enough:** the kernel guards `/proc/<pid>/root` with a ptrace access check. It passes with `SYS_PTRACE`, or if you run as the user of the target process.
- **`restricted` without `--custom` never starts here.** The profile demands a non-root user, busybox runs as root: `CreateContainerConfigError`.
- **On kind you see an extra file `product_uuid`** in the listing. It comes from kind, not from the image.
- **Loading busybox into kind yourself?** `kind load docker-image` can fail for multi-platform images with `content digest … not found`. Use `docker save --platform linux/<arch> busybox:1.37 -o busybox.tar` and `kind load image-archive busybox.tar`.

## CKA tip

`executable file not found` after `kubectl exec` means there is no such program in the image. Don't rebuild it, use `kubectl debug --target`. The examples are in `kubectl debug --help`.

## Sources

- [Debug Running Pods](https://kubernetes.io/docs/tasks/debug/debug-application/debug-running-pod/) — ephemeral containers, `--copy-to`, profiles
- [Ephemeral Containers](https://kubernetes.io/docs/concepts/workloads/pods/ephemeral-containers/) — they can't be changed or removed
- [Pod Security Standards](https://kubernetes.io/docs/concepts/security/pod-security-standards/) — allowed capabilities in `baseline`
- [proc_pid_root(5)](https://man7.org/linux/man-pages/man5/proc_pid_root.5.html), [ptrace(2)](https://man7.org/linux/man-pages/man2/ptrace.2.html) — access rules for `/proc/<pid>/root`
