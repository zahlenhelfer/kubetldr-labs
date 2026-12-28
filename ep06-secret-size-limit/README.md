# EP06 — Secret size limit: data: Too long

You update a third-party app, and the Secret with the vendor's bundle is suddenly rejected. The lab shows what the limit counts, what is really inside the bundle, and how to split it.

- Short: <!-- TODO: YouTube link (release Tue 2027-02-09) -->
- Blog post: <!-- TODO: kubetldr.com link -->

```text
$ kubectl apply --server-side -f vendor-bundle.yaml
The Secret "vendor-bundle" is invalid: data: Too long: may not be more than 1048576 bytes
```

Before Kubernetes 1.32 the message ends with `must have at most 1048576 bytes`.

## Why this happens

A Secret holds at most 1 MiB (1048576 bytes) of data, all keys together. The limit protects the memory of the API server and the kubelet, and no flag raises it. Kubernetes counts the bytes **before** base64, so a file of exactly 1 MiB still fits, although it is 1.33 MiB in the YAML.

The way around it is usually inside the bundle: only a few kilobytes are secret.

## What the lab shows

[`gen-bundle.sh`](gen-bundle.sh) builds a fake vendor bundle: a license, a certificate with its key, a config file, and a large product manual.

| Step | What you will see |
|---|---|
| 1 | last update: a 900 KiB bundle, applied |
| 2 | this update: a 1.2 MiB bundle, rejected; the last version stays in the cluster |
| 3 | what counts: exactly 1 MiB fits, one byte more does not, two keys are added up |
| 4 | the open bundle: license, certificate and key are about 4 KB |
| 5 | the fix: a TLS Secret, a Secret for the license, a ConfigMap for the config |
| 6 | the certificate is renewed, the license Secret stays untouched |

The steps live in [`steps.sh`](steps.sh) and are the same for both cluster variants. Every step checks its result and stops if it differs.

Checked against the API server of k3s v1.37.4+k3s1 (all steps). <!-- TODO: full k3s run on Ubuntu, kind run -->

## kind variant

Requirements: [kind](https://kind.sigs.k8s.io/), `kubectl`, `openssl`, Docker or Podman.

```bash
./lab.sh                               # creates kind cluster "secret-size" if missing
kind delete cluster --name secret-size # clean up
```

## k3s variant

A single-node [k3s](https://docs.k3s.io/) cluster. Needs Linux (a VM on macOS), `sudo`, `curl`, `openssl`, and `kubectl` installed **before** k3s ([install kubectl](https://kubernetes.io/docs/tasks/tools/install-kubectl-linux/)).

```bash
./k3s-lab.sh        # installs k3s if missing, waits for the node, runs the steps
./k3s-cleanup.sh    # removes k3s again
```

kubectl runs as root with the k3s admin kubeconfig `/etc/rancher/k3s/k3s.yaml` (`system:masters`). Use it on the node only and never copy it.

## Good to know

- **Why `--server-side`?** A plain `kubectl apply` also stores a copy of the manifest in an annotation, and annotations stop at 262144 bytes. A binary file of more than about 192 KiB already fails there. See [EP03](../ep03-server-side-apply/).
- **The app expects all files in one directory?** A projected volume puts the parts back together:

  ```yaml
  volumes:
  - name: bundle
    projected:
      sources:
      - secret: {name: app-license}
      - secret: {name: app-tls}
      - configMap: {name: app-config}
  ```

- **The app needs the large file at runtime?** Put it into the container image or on a volume.
- **One secret file is larger than 1 MiB?** Splitting by content does not help then. Encrypt the file, store it outside the cluster, and keep only the key in a Secret.
- **ConfigMaps have the same limit.** Moving the whole bundle into a ConfigMap changes nothing, except that it is no longer treated as secret.
- **Very large files fail with a different message:** `Request entity too large: limit is 3145728`. That is the limit for the whole request, and there base64 does count.
- **Helm runs into this limit, too.** It stores every release in a Secret, so a chart with large files can fail with the same error.

## Sources

- [Secrets](https://kubernetes.io/docs/concepts/configuration/secret/) — the 1 MiB limit and the reason for it, TLS Secrets
- [ConfigMaps](https://kubernetes.io/docs/concepts/configuration/configmap/) — the same limit for ConfigMaps
- [Projected volumes](https://kubernetes.io/docs/concepts/storage/projected-volumes/) — several Secrets and ConfigMaps in one directory
