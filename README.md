# open-balena-helm
OpenBalena Kubernetes Helm repository

Requirements:

Docker w/ kubernetes enabled
Install docker
Settings -> Kubernetes -> Enable Kubernetes

kubectl
https://kubernetes.io/docs/tasks/tools/

helm
https://helm.sh/docs/intro/install/


Installation:

1. Make a values file with new passwords, keys and certificates. It needs only bash and openssl. Run it
   once and keep the file safe: it holds every secret of the installation.

   ```bash
   curl -fsSLO https://raw.githubusercontent.com/evorada/open-balena-helm/master/scripts/gen-values.sh
   bash gen-values.sh <domain> <email>
   ```

2. Install cert-manager if the cluster has none.

3. Install the chart. Release and namespace must both be named `openbalena`.

   ```bash
   helm install openbalena oci://ghcr.io/evorada/charts/openbalena --version 2.2.0 \
     -n openbalena --create-namespace -f openbalena-values.yaml
   ```

   If the cluster restricts privileged pods, first create the namespace and label it
   `pod-security.kubernetes.io/enforce=privileged`. Nodes must be amd64 and use cgroup v2.

4. Point `<domain>` and `*.<domain>` at the external IP of service `openbalena-haproxy`.

Every push to `master` publishes the chart when `version` in `helm/Chart.yaml` is new.
