# EP01 — `kubectl create` vs. `kubectl apply`

Same YAML, two commands, opposite behavior: `create` fails if the object exists, `apply` makes the cluster match the file (create if missing, patch only the diff, otherwise unchanged).

- Short: <!-- TODO: YouTube link (release Tue 2027-01-05) -->
- Blog post: <!-- TODO: kubetldr.com link to "kubectl create vs. kubectl apply: same YAML, opposite behavior" -->

## What the lab shows

Every step runs in the namespace `ep01` on a scratch copy of [`web.yaml`](web.yaml) (a 2-replica nginx Deployment). The steps live in [`steps.sh`](steps.sh) and are the same for both cluster variants.

| Step | What you will see |
|---|---|
| 1 | second `kubectl create` → `Error from server (AlreadyExists)`, exit code 1 |
| 2 | `kubectl apply` on the created object → warning about the missing `last-applied-configuration` annotation, then `configured` |
| 3 | `apply` → `created`, `diff` preview (`replicas: 2` → `5`), `configured`, `unchanged` |
| 4 | the `last-applied-configuration` annotation kubectl uses for the three-way merge |
| 5 | `apply --server-side` → `serverside-applied`, field managers `kubectl-last-applied` and `kubectl` in `managedFields` |
| 6 | a second field manager (`ci`) wants `replicas: 3` → `Apply failed with 1 conflict: conflict with "kubectl": .spec.replicas` |

Outputs checked against Kubernetes v1.37 (kubectl v1.37.3).

## k3s variant

A single-node [k3s](https://docs.k3s.io/) cluster. Needs Linux (a VM on macOS, e.g. Multipass or Lima), `sudo`, `curl`, and `kubectl` installed **before** k3s ([install kubectl](https://kubernetes.io/docs/tasks/tools/install-kubectl-linux/)) — the k3s installer is told not to add its own `kubectl` symlink.

```bash
./k3s-lab.sh        # installs k3s if missing, waits for the node, runs steps 1-6
./k3s-cleanup.sh    # removes k3s again
```

kubectl runs as root with the k3s admin kubeconfig `/etc/rancher/k3s/k3s.yaml` (`system:masters`). Use it on the node only and never copy it. To look around afterwards:

```bash
sudo -i
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
kubectl -n ep01 get deploy web -o yaml --show-managed-fields
```

The deployment controller runs on k3s, so you will also see `web` scale from 2 to 5 pods — `kubectl -n ep01 get pods`.

## kind variant

Requirements: [kind](https://kind.sigs.k8s.io/), `kubectl`, Docker or Podman.

```bash
./lab.sh                                   # creates kind cluster "create-vs-apply" if missing
kind delete cluster --name create-vs-apply # clean up
```

## Rule of thumb

`create` for one-shots in your pipeline, `apply` for config changes.
