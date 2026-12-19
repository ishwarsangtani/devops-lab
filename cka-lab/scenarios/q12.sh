# shellcheck shell=bash
TITLE="PVC: bring MariaDB back"

task_q12() { cat <<'EOF'
A user accidentally deleted the MariaDB Deployment in namespace mariadb.
Its data must be kept: the PersistentVolume mariadb-pv still exists
(reclaim policy Retain).

 1. Create a PersistentVolumeClaim named mariadb in namespace mariadb:
      - access mode ReadWriteOnce
      - storage 250Mi
    It must bind to the existing PersistentVolume mariadb-pv.
 2. Edit /root/mariadb-deploy.yaml so the Deployment uses this PVC.
 3. Apply the file and make sure the Deployment is running and stable.
EOF
}

setup_q12() {
  need_cni
  install_local_path
  kubectl delete ns mariadb --ignore-not-found >/dev/null
  kubectl delete pv mariadb-pv --ignore-not-found >/dev/null
  ensure_ns mariadb
  kubectl apply -f - >/dev/null <<'EOF'
apiVersion: v1
kind: PersistentVolume
metadata:
  name: mariadb-pv
spec:
  capacity: {storage: 250Mi}
  accessModes: [ReadWriteOnce]
  persistentVolumeReclaimPolicy: Retain
  storageClassName: local-path
  hostPath:
    path: /mnt/data/mariadb
    type: DirectoryOrCreate
EOF
  cat > /root/mariadb-deploy.yaml <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: mariadb
  namespace: mariadb
spec:
  replicas: 1
  selector:
    matchLabels: {app: mariadb}
  template:
    metadata:
      labels: {app: mariadb}
    spec:
      containers:
      - name: mariadb
        image: mariadb:11
        env:
        - name: MARIADB_ALLOW_EMPTY_ROOT_PASSWORD
          value: "1"
        ports:
        - containerPort: 3306
        volumeMounts:
        - name: mariadb-data
          mountPath: /var/lib/mysql
      volumes:
      - name: mariadb-data
        persistentVolumeClaim:
          claimName: ""   # TODO
EOF
  kubectl get pv mariadb-pv
}

check_q12() {
  jqk "PVC mariadb is Bound" '.status.phase=="Bound"' -n mariadb pvc mariadb
  jqk "PVC is bound to mariadb-pv" '.spec.volumeName=="mariadb-pv"' -n mariadb pvc mariadb
  jqk "PVC asks for ReadWriteOnce and 250Mi" \
    '(.spec.accessModes|index("ReadWriteOnce")!=null) and .spec.resources.requests.storage=="250Mi"' -n mariadb pvc mariadb
  expect "/root/mariadb-deploy.yaml uses claimName mariadb" grep -qE 'claimName: *"?mariadb"?' /root/mariadb-deploy.yaml
  jqk "Deployment mariadb uses the PVC" \
    'any(.spec.template.spec.volumes[]; .persistentVolumeClaim.claimName=="mariadb")' -n mariadb deploy mariadb
  expect "Deployment mariadb is available" kubectl -n mariadb rollout status deploy/mariadb --timeout=120s
}

reset_q12() {
  kubectl delete ns mariadb --ignore-not-found >/dev/null
  kubectl delete pv mariadb-pv --ignore-not-found >/dev/null
  rm -f /root/mariadb-deploy.yaml
}
