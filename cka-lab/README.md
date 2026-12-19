# CKA 2026 practice lab

A hands-on lab for the 17 questions in the **"Practice Questions CKA EXAM 2026"** playlist by IT Kiddie.
It builds a real two-node kubeadm cluster on your Mac. Each question has a script that sets up the
scenario, prints the task, and **grades your answer** automatically.

| # | Topic | # | Topic |
|---|-------|---|-------|
| 1 | Helm: install Argo CD* | 10 | HorizontalPodAutoscaler |
| 2 | Sidecar container for logs* | 11 | CNI: install Calico (**do this first**) |
| 3 | Gateway API: migrate an Ingress | 12 | PVC: bring MariaDB back |
| 4 | Resource requests | 13 | cri-dockerd |
| 5 | StorageClass | 14 | Troubleshoot kube-apiserver |
| 6 | PriorityClass | 15 | Taints and tolerations |
| 7 | Ingress | 16 | NodePort Service |
| 8 | CRDs (cert-manager) | 17 | TLS: allow only TLSv1.3 |
| 9 | NetworkPolicy | | |

\* The playlist's public feed only listed videos #3 to #17. Questions 1 and 2 are the two
that usually go with this question set (Helm/Argo CD and sidecar). The videos may cover something else.

---

## Part 1. Build the cluster (one time, ~15 minutes)

**What you get:** two Ubuntu 24.04 VMs, `controlplane` and `node01` (2 CPU, 4 GB RAM each),
Kubernetes v1.35 with kubeadm and containerd, Helm, `k` alias and bash completion, and root SSH from
controlplane to node01, as in the exam. **No CNI is installed**: that is Question 11.

**You need:** a Mac (Apple Silicon or Intel) with at least 8 GB free RAM, 40 GB free disk, internet.
Multipass also runs on Windows and Linux; the scripts work there from a bash shell.

1. Install Multipass (skip if `multipass version` already works):
   ```bash
   brew install --cask multipass
   ```
2. Open a terminal in this `cka-lab` folder (for example `cd ~/git/devops-lab/cka-lab`) and make the
   scripts executable:
   ```bash
   chmod +x host/*.sh node/*.sh lab.sh scenarios/files/*.sh
   ```
3. Build the cluster:
   ```bash
   ./host/build-cluster.sh
   ```
   To match a different exam version: `K8S_MINOR=v1.34 ./host/build-cluster.sh`.
   More RAM per VM: `MEM=6G ./host/build-cluster.sh`.
4. Log in to the control plane and become root (every lab command runs as root on controlplane):
   ```bash
   multipass exec controlplane -- sudo -i
   ```
5. You should see both nodes `NotReady` (no CNI yet):
   ```bash
   kubectl get nodes
   ```

### The `lab` command (on controlplane, as root)

| Command | What it does |
|---|---|
| `lab list` | list all questions |
| `lab setup 5` | build the scenario for Question 5 and print the task |
| `lab task 5` | print the task again |
| `lab solution 5` | show the task and full solution here in the terminal |
| `lab setup all` | set up every question at once, except 11 and 14 |
| `lab check 5` | grade your work: every item shows PASS or FAIL |
| `lab reset 5` | remove the scenario, so the cluster is clean for the next one |

### Snapshots (run on your Mac, in the cka-lab folder)

```bash
./host/snapshot.sh save cni-ready
```
```bash
./host/snapshot.sh restore cni-ready
```
Take one right after Question 11. Restoring brings back a clean, working cluster in about a minute,
which makes it safe to break things (Questions 13 and 14) as often as you like.

Other host scripts: `./host/sync-lab.sh` (copy edited lab files into the VMs again),
`./host/destroy-cluster.sh` (delete both VMs).

### Recommended order

1. **Question 11 first** (nothing can run until there is a CNI), then `snapshot.sh save cni-ready`.
2. Questions 1–10, 12, 16, 17 in any order. Run `lab reset <n>` after each one
   (Question 4 reserves most of node01).
3. Questions 13, 15 and 14 last, in that order. Question 15 stops new Pods from being scheduled until you
   run `lab reset 15`, and Question 14 breaks kubectl until you fix it.
4. Then do them all again from a restored snapshot, timed. Aim for under 6 minutes per question.

---

## Part 2. The questions, with full solutions

For each question: run `lab setup <n>`, try it **without** looking at the solution, then `lab check <n>`.
Expand the solution only when you are stuck or to compare.

Exam habits worth practising every time:
```bash
export do="--dry-run=client -o yaml"     # already set: k create deploy x --image=nginx $do > x.yaml
kubectl explain <resource>.spec --recursive | less
```

---

### Question 11 — CNI: install a network plugin (do this first)

```bash
lab setup 11
```
**Task:** Install a CNI that lets Pods talk across nodes **and enforces NetworkPolicy**, from manifest
files (no Helm), using Pod CIDR `10.244.0.0/16`. Flannel and Calico manifests are in `/root/cni`.

<details><summary>Solution</summary>

Flannel does not enforce NetworkPolicy, so the answer is **Calico**.

```bash
cd /root/cni
kubectl create -f operator-crds.yaml
kubectl create -f tigera-operator.yaml
# the default pool is 192.168.0.0/16: change it to the cluster's Pod CIDR
grep cidr custom-resources.yaml
sed -i 's#cidr: 192.168.0.0/16#cidr: 10.244.0.0/16#' custom-resources.yaml
kubectl create -f custom-resources.yaml
watch kubectl get pods -n calico-system      # wait until all are Running (Ctrl+C)
kubectl get nodes                              # both Ready
```
Find the Pod CIDR yourself in the exam: `kubectl cluster-info dump | grep -m1 cluster-cidr`
or `grep cluster-cidr /etc/kubernetes/manifests/kube-controller-manager.yaml`.

Use `kubectl create` (not `apply`) for the operator manifests: they are too big for
`apply`'s last-applied annotation.

Then, **on your Mac**: `./host/snapshot.sh save cni-ready`
</details>

```bash
lab check 11
```

---

### Question 1 — Helm: install Argo CD

```bash
lab setup 1
```
**Task:** Add the Helm repo `argocd` (https://argoproj.github.io/argo-helm). CRDs are pre-installed.
Generate a template of chart `argo-cd` version 7.7.3 for namespace `argocd`, without CRDs, into
`/root/argo-helm.yaml`. Then install it with Helm as release `argocd`, same version and settings.

<details><summary>Solution</summary>

```bash
helm repo add argocd https://argoproj.github.io/argo-helm
helm repo update
helm search repo argocd/argo-cd --versions | grep 7.7.3
helm show values argocd/argo-cd --version 7.7.3 | grep -A3 '^crds:'   # find the CRD switch

helm template argocd argocd/argo-cd --version 7.7.3 \
  --namespace argocd --set crds.install=false > /root/argo-helm.yaml
grep -c 'kind: CustomResourceDefinition' /root/argo-helm.yaml          # 0

helm install argocd argocd/argo-cd --version 7.7.3 \
  --namespace argocd --set crds.install=false
kubectl -n argocd get pods
```
</details>

```bash
lab check 1
```

---

### Question 2 — Sidecar container for logs

```bash
lab setup 2
```
**Task:** Add a container `sidecar` (busybox:stable, `/bin/sh -c "tail -n+1 -f /var/log/synergy-deployment.log"`)
to Deployment `synergy-deployment`, sharing a volume mounted at `/var/log`.

<details><summary>Solution</summary>

```bash
kubectl get deploy synergy-deployment -o yaml > q2.yaml
vim q2.yaml
```
Add a shared `emptyDir` volume, mount it in the existing container, and add the sidecar as a **second
normal container**:

```yaml
    spec:
      containers:
      - name: synergy
        # ...existing fields unchanged...
        volumeMounts:
        - name: log-volume
          mountPath: /var/log
      - name: sidecar
        image: busybox:stable
        command: ["/bin/sh", "-c", "tail -n+1 -f /var/log/synergy-deployment.log"]
        volumeMounts:
        - name: log-volume
          mountPath: /var/log
      volumes:
      - name: log-volume
        emptyDir: {}
```
The sidecar may restart once if it starts before the log file exists. That is normal.

Do not use the native-sidecar form (an init container with `restartPolicy: Always`) with this exact
command: it starts **before** the app, `tail -f` exits because the file is not there yet, and the Pod
hangs in `Init:CrashLoopBackOff`. It only works with `tail -F`, which waits for the file.

```bash
kubectl apply -f q2.yaml
kubectl rollout status deploy synergy-deployment
kubectl logs deploy/synergy-deployment -c sidecar
```
</details>

```bash
lab check 2
```

---

### Question 3 — Gateway API: migrate an Ingress

```bash
lab setup 3
```
**Task:** Replace Ingress `web` with Gateway `web-gateway` (class `nginx`, HTTPS on 443,
host `gateway.web.k8s.local`, TLS secret `web-tls`) and HTTPRoute `web-route` (same rules). Delete the Ingress.

<details><summary>Solution</summary>

Read the current Ingress first so you copy the right host, secret, path and backend:
```bash
kubectl get ingress web -o yaml
kubectl get gatewayclass
```
```yaml
# q3.yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: web-gateway
  namespace: default
spec:
  gatewayClassName: nginx
  listeners:
  - name: https
    protocol: HTTPS
    port: 443
    hostname: gateway.web.k8s.local
    tls:
      mode: Terminate
      certificateRefs:
      - kind: Secret
        name: web-tls
---
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: web-route
  namespace: default
spec:
  parentRefs:
  - name: web-gateway
  hostnames:
  - gateway.web.k8s.local
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: /
    backendRefs:
    - name: web
      port: 80
```
```bash
kubectl apply -f q3.yaml
kubectl delete ingress web
kubectl get gateway,httproute
```
Docs to bookmark: https://gateway-api.sigs.k8s.io/guides/tls/ and the HTTPRoute guide.

Note: the lab installs the Gateway API CRDs and the GatewayClass but no Gateway controller, so the
Gateway stays "Unknown/not programmed". The exam grades the objects, which is what `lab check 3` does.
</details>

```bash
lab check 3
```

---

### Question 4 — Resource requests

```bash
lab setup 4
```
**Task:** Scale `wordpress` to 0, set equal CPU/memory requests so 3 Pods share node01 fairly (with
overhead), use identical requests for the init and main containers, scale back to 3.

<details><summary>Solution</summary>

```bash
kubectl get pods -l app=wordpress            # some Pending
kubectl scale deploy wordpress --replicas 0
kubectl describe node node01 | grep -A6 Allocatable
kubectl describe node node01 | grep -A10 'Allocated resources'
```
Work it out, for example with allocatable `cpu: 2`, `memory: ~3.8Gi`:
- subtract what other Pods (calico-node, kube-proxy, coredns...) already request
- keep ~10–15% overhead
- divide by 3 → about **cpu 400m, memory 800Mi** per Pod (use your own numbers)

```bash
kubectl edit deploy wordpress
```
Set the same block in **both** `initContainers[0]` and `containers[0]`:
```yaml
        resources:
          requests:
            cpu: 400m
            memory: 800Mi
```
```bash
kubectl scale deploy wordpress --replicas 3
kubectl get pods -l app=wordpress -o wide    # 3/3 Running
```
Why identical: a Pod's effective request is max(largest init container, sum of app containers), so an
init container with bigger requests would keep the Pod from fitting.

Afterwards: `lab reset 4` (frees node01 for the next questions).
</details>

```bash
lab check 4
```

---

### Question 5 — StorageClass

```bash
lab setup 5
```
**Task:** Create StorageClass `low-latency` (provisioner `rancher.io/local-path`,
`WaitForFirstConsumer`) and make it the only default.

<details><summary>Solution</summary>

```yaml
# q5.yaml
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: low-latency
  annotations:
    storageclass.kubernetes.io/is-default-class: "true"
provisioner: rancher.io/local-path
reclaimPolicy: Delete
volumeBindingMode: WaitForFirstConsumer
```
```bash
kubectl apply -f q5.yaml
kubectl patch sc local-path -p '{"metadata":{"annotations":{"storageclass.kubernetes.io/is-default-class":"false"}}}'
kubectl get sc          # only low-latency shows (default)
```
</details>

```bash
lab check 5
```

---

### Question 6 — PriorityClass

```bash
lab setup 6
```
**Task:** Create PriorityClass `high-priority` with a value one less than the highest user-defined class,
and patch Deployment `busybox-logger` (namespace `priority`) to use it.

<details><summary>Solution</summary>

```bash
kubectl get priorityclass --sort-by=.value     # ignore system-cluster-critical / system-node-critical
# highest user-defined: max-user-priority = 1000000  ->  999999
kubectl create priorityclass high-priority --value=999999 --description="high priority user workloads"
kubectl -n priority patch deploy busybox-logger \
  -p '{"spec":{"template":{"spec":{"priorityClassName":"high-priority"}}}}'
kubectl -n priority rollout status deploy busybox-logger
kubectl -n priority get pods -o custom-columns=NAME:.metadata.name,PRIO:.spec.priority
```
</details>

```bash
lab check 6
```

---

### Question 7 — Ingress

```bash
lab setup 7
```
**Task:** NodePort Service `echo-service` (8080) for Deployment `echoserver` in `echo-sound`, and Ingress
`echo` for `http://example.org/echo`.

<details><summary>Solution</summary>

```bash
kubectl -n echo-sound expose deploy echoserver --name echo-service \
  --type NodePort --port 8080 --target-port 8080
kubectl -n echo-sound create ingress echo --class nginx \
  --rule="example.org/echo*=echo-service:8080"      # the * makes pathType Prefix
kubectl -n echo-sound get ingress echo -o yaml

# test through the ingress controller
NP=$(kubectl -n ingress-nginx get svc ingress-nginx-controller -o jsonpath='{.spec.ports[?(@.name=="http")].nodePort}')
curl -H "Host: example.org" "http://node01:$NP/echo?msg=hello"     # prints: hello
```
</details>

```bash
lab check 7
```

---

### Question 8 — CRDs (cert-manager)

```bash
lab setup 8
```
**Task:** Verify cert-manager; list all cert-manager CRDs to `/root/resources.yaml` (default output);
save the docs of the Certificate `spec.subject` field to `/root/subject.yaml`.

<details><summary>Solution</summary>

```bash
kubectl -n cert-manager get pods
kubectl get crd | grep cert-manager > /root/resources.yaml
kubectl explain certificate.spec.subject > /root/subject.yaml
# if "certificate" is ambiguous:
# kubectl explain certificates.spec.subject --api-version=cert-manager.io/v1 > /root/subject.yaml
cat /root/resources.yaml /root/subject.yaml
```
</details>

```bash
lab check 8
```

---

### Question 9 — NetworkPolicy

```bash
lab setup 9
```
**Task:** Apply the one policy from `/root/netpol` that lets frontend reach backend with the least
permission. Do not touch `deny-all`.

<details><summary>Solution</summary>

```bash
cat /root/netpol/*.yaml
kubectl get pods -A --show-labels | grep -E 'frontend|backend'
```
- `netpol-1.yaml` (policy-a): `ingress: [{}]` allows **everything**.
- `netpol-2.yaml` (policy-b): `namespaceSelector` and `podSelector` are **two list items** = OR:
  any Pod in namespace frontend, **or** any Pod labelled app=frontend in the backend namespace.
- `netpol-3.yaml` (policy-c): both selectors in **one item** = AND: only Pods labelled
  app=frontend **in** namespace frontend, on port 80. This is the least permissive.

```bash
kubectl apply -f /root/netpol/netpol-3.yaml
kubectl -n frontend exec deploy/frontend -- wget -qO- -T 3 http://backend-svc.backend   # works
kubectl -n other exec deploy/intruder -- wget -qO- -T 3 http://backend-svc.backend      # times out
```
</details>

```bash
lab check 9
```

---

### Question 10 — HorizontalPodAutoscaler

```bash
lab setup 10
```
**Task:** HPA `apache-server` in `autoscale`: 50% CPU, min 1, max 4, scale-down stabilization 30s.

<details><summary>Solution</summary>

`kubectl autoscale` cannot set `behavior`, so write YAML (copy the skeleton from the HPA walkthrough in the docs):
```yaml
# q10.yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: apache-server
  namespace: autoscale
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: apache-server
  minReplicas: 1
  maxReplicas: 4
  metrics:
  - type: Resource
    resource:
      name: cpu
      target:
        type: Utilization
        averageUtilization: 50
  behavior:
    scaleDown:
      stabilizationWindowSeconds: 30
```
```bash
kubectl apply -f q10.yaml
kubectl -n autoscale get hpa -w      # TARGETS shows e.g. 1%/50% after ~1 minute
```
</details>

```bash
lab check 10
```

---

### Question 12 — PVC: bring MariaDB back

```bash
lab setup 12
```
**Task:** Create PVC `mariadb` (RWO, 250Mi) in `mariadb` that binds to PV `mariadb-pv`, use it in
`/root/mariadb-deploy.yaml`, apply, make it run.

<details><summary>Solution</summary>

```bash
kubectl get pv mariadb-pv -o yaml | grep -E 'storageClassName|accessModes|storage:' -A1
```
The PV has `storageClassName: local-path`. Your PVC must ask for the **same class**; otherwise it gets the
default class (e.g. `low-latency` from Q5) and a brand-new empty volume instead of the old data.

```yaml
# q12-pvc.yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: mariadb
  namespace: mariadb
spec:
  storageClassName: local-path
  accessModes: [ReadWriteOnce]
  resources:
    requests:
      storage: 250Mi
```
```bash
kubectl apply -f q12-pvc.yaml
sed -i 's/claimName: ""   # TODO/claimName: mariadb/' /root/mariadb-deploy.yaml
kubectl apply -f /root/mariadb-deploy.yaml
kubectl -n mariadb get pvc,pods          # Bound to mariadb-pv, pod Running
```
(`local-path` is WaitForFirstConsumer, so the PVC is Pending until the Pod exists. That is normal.)
</details>

```bash
lab check 12
```

---

### Question 15 — Taints and tolerations

```bash
lab setup 15
```
**Task:** Taint node01 `PERMISSION=granted:NoSchedule`; create Pod `nginx` that tolerates it and runs on node01.

<details><summary>Solution</summary>

```bash
kubectl taint node node01 PERMISSION=granted:NoSchedule
kubectl run nginx --image=nginx:stable $do > q15.yaml
vim q15.yaml
```
```yaml
spec:
  tolerations:
  - key: PERMISSION
    operator: Equal
    value: granted
    effect: NoSchedule
  nodeSelector:
    kubernetes.io/hostname: node01
  containers:
  - name: nginx
    image: nginx:stable
```
```bash
kubectl apply -f q15.yaml
kubectl get pod nginx -o wide
```
Afterwards: `lab reset 15` (removes the taint).
</details>

```bash
lab check 15
```

---

### Question 16 — NodePort Service

```bash
lab setup 16
```
**Task:** Expose port 80/tcp (named `http`) on container `nginx` of Deployment `front-end`
(namespace `spline-reticulator`), then Service `front-end-svc`, NodePort 30080.

<details><summary>Solution</summary>

```bash
kubectl -n spline-reticulator edit deploy front-end
```
```yaml
      containers:
      - name: nginx
        image: nginx:stable
        ports:
        - name: http
          containerPort: 80
          protocol: TCP
```
```yaml
# q16-svc.yaml
apiVersion: v1
kind: Service
metadata:
  name: front-end-svc
  namespace: spline-reticulator
spec:
  type: NodePort
  selector:
    app: front-end
  ports:
  - port: 80
    targetPort: 80
    nodePort: 30080
    protocol: TCP
```
```bash
kubectl apply -f q16-svc.yaml
kubectl -n spline-reticulator get endpointslices
curl http://node01:30080
```
</details>

```bash
lab check 16
```

---

### Question 17 — TLS: allow only TLSv1.3

```bash
lab setup 17
```
**Task:** Change ConfigMap `nginx-config` (namespace `nginx-static`) to allow only TLSv1.3, make the Pods use
it, map `ckaquestion.k8s.local` to the Service IP in `/etc/hosts`, verify with curl.

<details><summary>Solution</summary>

```bash
kubectl -n nginx-static get cm nginx-config -o yaml > q17-cm.yaml
grep immutable q17-cm.yaml          # immutable: true -> edit is refused, must delete + recreate
vim q17-cm.yaml                      # ssl_protocols TLSv1.3;

# stop the old Pod first, THEN replace the ConfigMap, then start again
kubectl -n nginx-static scale deploy nginx-static --replicas 0
kubectl -n nginx-static wait --for=delete pod -l app=nginx-static --timeout=60s
kubectl replace --force -f q17-cm.yaml
kubectl -n nginx-static scale deploy nginx-static --replicas 1
kubectl -n nginx-static rollout status deploy nginx-static
kubectl -n nginx-static exec deploy/nginx-static -- grep ssl_protocols /etc/nginx/nginx.conf

IP=$(kubectl -n nginx-static get svc nginx-service -o jsonpath='{.spec.clusterIP}')
echo "$IP ckaquestion.k8s.local" >> /etc/hosts

curl -vk --tls-max 1.2 https://ckaquestion.k8s.local    # fails: protocol version alert
curl -vk --tlsv1.3 https://ckaquestion.k8s.local        # Hello from nginx-static
```
Why not just `rollout restart`? The kubelet caches an **immutable** ConfigMap for as long as a Pod on the
node uses it. A rolling restart starts the new Pod while the old one is still there, so the new Pod gets
the old cached config and TLS 1.2 keeps working. For a normal (mutable) ConfigMap, `rollout restart` is enough.
</details>

```bash
lab check 17
```

---

### Question 13 — cri-dockerd (on node01)

```bash
lab setup 13
```
**Task:** On node01 install `/root/cri-dockerd.deb`, enable and start `cri-docker`, and set (persistently)
`net.bridge.bridge-nf-call-iptables=1`, `net.ipv6.conf.all.forwarding=1`, `net.ipv4.ip_forward=1`,
`net.netfilter.nf_conntrack_max=131072`.

<details><summary>Solution</summary>

```bash
ssh node01
dpkg -i /root/cri-dockerd.deb
systemctl enable --now cri-docker.service
systemctl status cri-docker.service --no-pager

cat <<'EOF' > /etc/sysctl.d/99-cka.conf
net.bridge.bridge-nf-call-iptables = 1
net.ipv6.conf.all.forwarding = 1
net.ipv4.ip_forward = 1
net.netfilter.nf_conntrack_max = 131072
EOF
sysctl --system
sysctl net.ipv6.conf.all.forwarding net.netfilter.nf_conntrack_max
exit
```
Run `lab check 13` back on **controlplane** (it checks node01 over SSH).
</details>

```bash
lab check 13
```

---

### Question 14 — Troubleshoot a broken control plane

```bash
lab setup 14
```
**Task:** kubectl no longer works and something else is broken. Fix everything so all control-plane Pods
run and new Pods get scheduled.

<details><summary>Solution</summary>

When kubectl is down, go one layer lower:
```bash
kubectl get nodes                       # connection refused
crictl ps -a | grep -E 'apiserver|scheduler|etcd|controller'
crictl logs $(crictl ps -a --name kube-apiserver -q | head -1) 2>&1 | tail -20
# or: ls /var/log/pods/ ; tail /var/log/pods/kube-system_kube-apiserver-*/kube-apiserver/*.log
journalctl -u kubelet --no-pager | tail -30
```
**Fault 1, kube-apiserver:** logs show it cannot reach etcd at `127.0.0.1:2380`. 2380 is etcd's
**peer** port; clients use **2379**.
```bash
grep -n etcd-servers /etc/kubernetes/manifests/kube-apiserver.yaml
grep -n listen-client-urls /etc/kubernetes/manifests/etcd.yaml     # confirms 2379
vim /etc/kubernetes/manifests/kube-apiserver.yaml   # --etcd-servers=https://127.0.0.1:2379
watch crictl ps                                     # wait for kube-apiserver to stay Running
kubectl get nodes
```
**Fault 2, kube-scheduler:** new Pods stay Pending. Check it:
```bash
kubectl -n kube-system get pods
kubectl -n kube-system logs kube-scheduler-controlplane    # or crictl logs
# error: stat /etc/kubernetes/scheduler.config: no such file or directory
ls /etc/kubernetes/*.conf
vim /etc/kubernetes/manifests/kube-scheduler.yaml   # --kubeconfig=/etc/kubernetes/scheduler.conf
```
Rules of thumb: never leave backup copies in `/etc/kubernetes/manifests` (the kubelet runs every file
there); after editing a static Pod manifest, give the kubelet 20–60 seconds.

Stuck? `lab reset 14` puts the original manifests back.
</details>

```bash
lab check 14
```

---

## Troubleshooting the lab itself

| Problem | Fix |
|---|---|
| `lab: command not found` | you are not root on controlplane: `sudo -i` |
| `A node is NotReady` on every setup | finish Question 11 first |
| Pods Pending everywhere | Q4 or Q15 left behind: `lab reset 4`, `lab reset 15` |
| Image pulls are slow | the first run of each question downloads images; later runs are fast |
| You broke the cluster | on the Mac: `./host/snapshot.sh restore cni-ready` |
| Edited a lab file on the Mac | `./host/sync-lab.sh` |
| `multipass launch` times out | `multipass launch` again, or restart Multipass from its menu bar icon |

Pinned add-on versions (change them in `lib.sh`): Calico v3.33.1, Flannel v0.28.11,
Gateway API v1.4.1, cert-manager v1.22.0, local-path-provisioner v0.0.39, ingress-nginx v1.15.1,
metrics-server v0.9.1, cri-dockerd 0.4.11, Argo CD chart 7.7.3.
