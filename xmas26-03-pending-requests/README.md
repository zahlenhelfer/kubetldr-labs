# XMAS26 3/5 — Pending all night

```
Warning  FailedScheduling  0/3 nodes are available: 1 node(s) had untolerated taint(s), 2 Insufficient cpu.
```

`kubectl top nodes` says the workers are almost idle. So why?

- Short: <!-- TODO: YouTube link -->

## Run the lab

```bash
./setup.sh      # shared cluster: each worker offers 4 CPUs (WORKER_CPUS=4), metrics-server installed
```

The story: every node is a workbench with four stools, one stool = one CPU. A pod books its stools before it starts — that's the CPU request. The `gift-wrapper` pods booked about three stools on every bench and fell asleep (they run `pause`). The `toy-painter` wants two.

**Task:** get `toy-painter` scheduled. It really only needs one CPU. Then `./verify.sh`.

> The workers are kind containers on your machine. `ensure_cluster` sets the workers' kubelet `--system-reserved` CPU so that each worker's **allocatable** CPU is 4. Created the cluster with 2-CPU workers for an earlier version of this lab? `kind delete cluster --name sleigh-prod && ./setup.sh`.

<details><summary>Hints</summary>

- Compare `kubectl top nodes` with the **Allocated resources** section of `kubectl describe node`.
- Which node is the "untolerated taint"? `kubectl describe node` shows the taints.

</details>

<details><summary>Solution</summary>

The scheduler places pods by **requests**, not usage. Each worker has 4 CPUs allocatable, `gift-wrapper` has booked ~2.8 of them (incl. kindnet), so ~1.2 are left: `cpu: 2` doesn't fit, `cpu: 1` does. The untolerated taint is the control plane.

```bash
kubectl top nodes
kubectl describe node sleigh-prod-worker | grep -A 8 "Allocated resources"
kubectl describe node sleigh-prod-control-plane | grep Taints
kubectl set resources deploy/toy-painter -n workshop --requests=cpu=1     # 1 = 1000m
```

The other fix — right-sizing the over-booked `gift-wrapper` — is usually the better one in real clusters.
</details>

## k3s variant

The same scenario on a single-node [k3s](https://docs.k3s.io/) cluster. Needs Linux (a VM on macOS) with **at least 4 vCPUs**, `sudo`, and `kubectl` installed **before** k3s ([install kubectl](https://kubernetes.io/docs/tasks/tools/install-kubectl-linux/)). `k3s-setup.sh` reserves the CPUs above 4 for the system (kubelet `system-reserved`, via a k3s config drop-in), so the node offers exactly 4 allocatable CPUs; metrics-server is packaged with k3s.

```bash
./k3s-setup.sh                      # k3s, 4 allocatable CPUs, gift-wrapper + toy-painter
sudo -i
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml   # admin kubeconfig (system:masters): root only, never copy it
kubectl describe pod -n workshop -l app=toy-painter
```

One node instead of three, and the k3s server node is schedulable (no control-plane taint), so the event reads `0/1 nodes are available: 1 Insufficient cpu.` **Task:** same as above. Check with `./k3s-verify.sh`, remove everything with `./k3s-cleanup.sh`.

## CKA tip

Scheduling = requests. `Insufficient cpu` on idle nodes? Don't trust `top` — sum up the requests in **Allocated resources**. And if a container sets only a limit, Kubernetes copies the limit into the request, so the limit decides placement after all ([Resource Management for Pods and Containers](https://kubernetes.io/docs/concepts/configuration/manage-resources-containers/)).
