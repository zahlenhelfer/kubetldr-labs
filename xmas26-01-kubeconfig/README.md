# XMAS26 1/5 — Santa can't reach his own cluster

```
$ kubectl get pods -n reindeer
The connection to the server localhost:8080 was refused - did you specify the right host or port?
```

The cluster is fine. `localhost:8080` is kubectl's fallback when it finds **no kubeconfig at all** — no `KUBECONFIG` variable, no `~/.kube/config`.

- Short: <!-- TODO: YouTube link -->

## Run the lab

```bash
./setup.sh                                 # kind cluster "sleigh-prod" (shared by all XMAS26 labs)
docker exec -it -e KUBECONFIG= sleigh-prod-control-plane bash   # a clean shell, no kubeconfig
kubectl get pods -n reindeer               # -> localhost:8080 refused
```

**Task:** make `kubectl` on the control-plane node talk to the cluster, using the context `sleigh-prod`. Then run `./verify.sh` on your machine.

<details><summary>Hints</summary>

- kubeadm writes an admin kubeconfig to `/etc/kubernetes/`.
- `kubectl config get-contexts` shows which context is marked with `*`.
</details>

<details><summary>Solution</summary>

```bash
export KUBECONFIG=/etc/kubernetes/admin.conf   # kubeadm control plane
kubectl config get-contexts                     # * sleigh-staging (an unreachable cluster)
kubectl config use-context sleigh-prod
kubectl get pods -n reindeer
```
</details>

## k3s variant

The same situation without kind, on a single-node [k3s](https://docs.k3s.io/) cluster. Needs Linux (a VM on macOS), `sudo`, and `kubectl` installed **before** k3s ([install kubectl](https://kubernetes.io/docs/tasks/tools/install-kubectl-linux/)) — the k3s installer then skips its own `kubectl` symlink, and the upstream kubectl doesn't know where k3s keeps its kubeconfig.

```bash
./k3s-setup.sh                      # k3s, namespace reindeer, and /root/sleigh-staging.yaml (points nowhere)
kubectl get pods -n reindeer        # -> localhost:8080 refused
```

**Task:** as root, use `KUBECONFIG=/root/sleigh-staging.yaml:/etc/rancher/k3s/k3s.yaml` and make `kubectl get pods -n reindeer` work — without editing the k3s admin kubeconfig. Then run `./k3s-verify.sh`. Remove everything with `./k3s-cleanup.sh`.

> `/etc/rancher/k3s/k3s.yaml` grants unrestricted admin access (`system:masters`). Use it as root on the node; don't copy it into home directories, CI or chat.

<details><summary>Solution</summary>

```bash
sudo -i
export KUBECONFIG=/root/sleigh-staging.yaml:/etc/rancher/k3s/k3s.yaml   # the first file wins current-context
kubectl get pods -n reindeer --request-timeout=5s                       # i/o timeout: right file, wrong cluster
kubectl config get-contexts
kubectl config use-context default                                      # the k3s context ("default" unless renamed)
kubectl get pods -n reindeer
```
</details>

## CKA tip

Know where you are before you change anything. The current exam names a host per task that you `ssh` into ([exam instructions](https://docs.linuxfoundation.org/tc-docs/certification/tips-cka-and-ckad)); older versions gave you a `kubectl config use-context` command per task. Perfect YAML on the wrong cluster still scores 0.

Clean up after the last XMAS26 lab: `kind delete cluster --name sleigh-prod`
