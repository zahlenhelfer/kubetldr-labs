# EP04 — To dash, or not to dash

One dash too many in a NetworkPolicy, and you open your database to everyone next door. The two manifests differ in a single character, `podSelector` even starts in the same column, and Kubernetes accepts both without a warning.

- Short: <!-- TODO: YouTube link (release Tue 2027-01-26) -->
- Blog post: <!-- TODO: kubetldr.com link -->

## The two policies

**One dash = AND** ([`policy-one-dash.yaml`](policy-one-dash.yaml)): `api` pods in namespaces labeled `team: shop`.

```yaml
  - from:
    - namespaceSelector:
        matchLabels: {team: shop}
      podSelector:
        matchLabels: {app: api}
```

**Extra dash = OR** ([`policy-extra-dash.yaml`](policy-extra-dash.yaml)): every pod in namespaces labeled `team: shop`, plus `api` pods in the policy's own namespace.

```yaml
  - from:
    - namespaceSelector:
        matchLabels: {team: shop}
    - podSelector:
        matchLabels: {app: api}
```

Think of a checkpoint for traffic: every dash under `from` is a barrier gate, every selector under it is a check at that gate. The barrier only goes up when every check at that gate passes.

## What the lab shows

A Postgres pod `db` runs in the namespace `data`. Four client pods try to reach it on port 5432.

| Client | No policy | One dash (AND) | Extra dash (OR) |
|---|---|---|---|
| `shop/api` | open | open | open |
| `shop/frontend` | open | blocked | **open** |
| `data/api` | open | blocked | **open** |
| `data/frontend` | open | blocked | blocked |

| Step | What you will see |
|---|---|
| 1 | no policy: all four clients get in |
| 2 | one dash: only `shop/api` gets in, `kubectl describe` shows one `From:` block |
| 3 | extra dash: applied without a warning, three clients get in, `kubectl describe` shows two `From:` blocks |
| 4 | wrong indent ([too deep](policy-too-deep.yaml), [too shallow](policy-too-shallow.yaml)): rejected with `unknown field` |
| 5 | dash removed: only `shop/api` is left |

The steps live in [`steps.sh`](steps.sh) and are the same for both cluster variants. Every step checks the table above and stops if the result differs.

Checked on kind with Kubernetes v1.37.0 (all steps, real traffic). <!-- TODO: k3s run -->

## kind variant

Requirements: [kind](https://kind.sigs.k8s.io/) v0.24 or newer (older versions do not enforce NetworkPolicies), `kubectl`, Docker or Podman.

```bash
./lab.sh                            # creates kind cluster "one-dash" if missing
kind delete cluster --name one-dash # clean up
```

## k3s variant

A single-node [k3s](https://docs.k3s.io/) cluster. k3s enforces NetworkPolicies unless it was started with `--disable-network-policy`. Needs Linux (a VM on macOS), `sudo`, `curl`, and `kubectl` installed **before** k3s ([install kubectl](https://kubernetes.io/docs/tasks/tools/install-kubectl-linux/)).

```bash
./k3s-lab.sh        # installs k3s if missing, waits for the node, runs the steps
./k3s-cleanup.sh    # removes k3s again
```

kubectl runs as root with the k3s admin kubeconfig `/etc/rancher/k3s/k3s.yaml` (`system:masters`). Use it on the node only and never copy it.

## Good to know

- **"Rejected" is a kubectl default.** kubectl asks the API server for strict field validation. With `--validate=warn`, the too-deep variant is stored with only a warning, the pod selector is dropped, and the whole `shop` namespace gets in.
- **A rejected policy protects nothing.** If the policy is new and gets rejected, the database has no policy at all.
- **Same trap one level up:** `- ports:` as its own list item is a second rule, and it allows that port from everywhere.
- **`team: shop` is a lab label.** In production, prefer `kubernetes.io/metadata.name`, which the control plane sets on every namespace.

## CKA tip

Run `kubectl describe networkpolicy` and count the `From:` blocks. Each one is a gate.

## Sources

- [Network Policies](https://kubernetes.io/docs/concepts/services-networking/network-policies/) — both manifests side by side, and the advice to check with `kubectl describe`
- [NetworkPolicy v1 API reference](https://kubernetes.io/docs/reference/kubernetes-api/networking/network-policy-v1/) — items in `from` are combined with a logical OR; both selectors in one item select matching pods in matching namespaces
- [Kubernetes API Concepts](https://kubernetes.io/docs/reference/using-api/api-concepts/) — field validation: `Strict`, `Warn`, `Ignore`
