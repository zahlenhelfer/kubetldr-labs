# EP03 — Too long: may not be more than 262144 bytes

Same pipeline, same command, one new line in a ConfigMap, and `kubectl apply` fails: the annotations are too long. But the file has no annotations. The lab shows where they come from, what they are for, and how server-side apply gets rid of the problem.

- Short: <!-- TODO: YouTube link (release Tue 2027-01-19) -->
- Blog post: <!-- TODO: kubetldr.com link -->

```text
$ kubectl apply -f web.yaml
deployment.apps/web unchanged
The ConfigMap "redirects" is invalid: metadata.annotations: Too long: may not be more than 262144 bytes
```

Before Kubernetes 1.32 the message ends with `must have at most 262144 bytes`.

## Why this happens

kubectl keeps no state. To know what you deleted from your file, it needs your last version, so every client-side `kubectl apply` stores the **whole manifest** in the annotation `kubectl.kubernetes.io/last-applied-configuration`. All annotations of an object together may be 262144 bytes (256 KiB). Your file grows, the copy grows with it, and at some point the copy no longer fits, even though the data itself is far below the ConfigMap limit of 1 MiB.

With `kubectl apply --server-side`, the API server records which fields belong to you in `metadata.managedFields`: field names only, no values, no copy.

## What the lab shows

`web.yaml` contains a small Deployment and a ConfigMap with a list of redirects. It is about 280 KB, so [`gen-web.sh`](gen-web.sh) generates it. The nginx pods only mount the list, they don't use it.

| Step | What you will see |
|---|---|
| 1 | yesterday: 6716 redirects, `kubectl apply` works |
| 2 | today: one more line, `kubectl apply` fails |
| 3 | the hidden copy, and that `kubectl describe` does not show it |
| 4 | what the copy is for: delete a key from the file, with and without the copy |
| 5 | the fix: `kubectl apply --server-side`, the copy is gone |
| 6 | a plain `kubectl apply` on the same object fails again |

Step 4 in detail. You delete the key `debug` from your file, and someone else has added the key `from-hr` in the cluster:

| Apply | `debug` | `from-hr` |
|---|---|---|
| client-side, with the copy | removed | kept |
| client-side, copy missing | **still there** | kept |
| server-side, no copy needed | removed | kept |

The steps live in [`steps.sh`](steps.sh) and are the same for both cluster variants. Every step checks its result and stops if it differs.

Checked on kind with Kubernetes v1.37.0 and against a Kubernetes v1.38.0 API server (all steps). <!-- TODO: k3s run -->

## kind variant

Requirements: [kind](https://kind.sigs.k8s.io/), `kubectl`, Docker or Podman.

```bash
./lab.sh                            # creates kind cluster "too-long" if missing
kind delete cluster --name too-long # clean up
```

## k3s variant

A single-node [k3s](https://docs.k3s.io/) cluster. Needs Linux (a VM on macOS), `sudo`, `curl`, and `kubectl` installed **before** k3s ([install kubectl](https://kubernetes.io/docs/tasks/tools/install-kubectl-linux/)).

```bash
./k3s-lab.sh        # installs k3s if missing, waits for the node, runs the steps
./k3s-cleanup.sh    # removes k3s again
```

kubectl runs as root with the k3s admin kubeconfig `/etc/rancher/k3s/k3s.yaml` (`system:masters`). Use it on the node only and never copy it.

## Good to know

- **It is not only ConfigMaps.** Large CRDs and Grafana dashboards run into the same error.
- **See the copy yourself:** `kubectl apply view-last-applied configmap/redirects -n ep03`.
- **Server-side apply does not lift the size limit of the object.** A ConfigMap with more than 1 MiB of data is still rejected.
- **A rejected ConfigMap does not stop the rest of the file.** If the same `web.yaml` also changes the Deployment, you get the new app version with the old configuration.
- **The new line is longer than the others on purpose.** When you switch an existing object to `--server-side`, kubectl keeps the old copy up to date as long as it still fits, and drops it once it is too big.
- **`--force-conflicts` is not a default setting.** If server-side apply reports a conflict, another manager owns that field. Look at who it is before you overwrite it.

## Sources

- [Declarative management of Kubernetes objects](https://kubernetes.io/docs/tasks/manage-kubernetes-objects/declarative-config/) — what the last-applied annotation is for and how deletions are calculated
- [Server-Side Apply](https://kubernetes.io/docs/reference/using-api/server-side-apply/) — field management, conflicts, migration from client-side apply
- [ConfigMaps](https://kubernetes.io/docs/concepts/configuration/configmap/) — the 1 MiB limit
