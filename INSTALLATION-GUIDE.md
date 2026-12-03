 
# ClusterShift – Installation and Deployment Guide

This guide explains how to install, configure, and run the **ClusterShift – Kubernetes Cluster Upgrade & Migration Automation** project from scratch.

ClusterShift demonstrates a controlled application and PostgreSQL database migration between two independent Kubernetes clusters running different Kubernetes versions.

## Table of Contents

1. Project Overview
2. Prerequisites
3. Clone the Repository
4. Create Source Kubernetes Cluster
5. Create Target Kubernetes Cluster
6. Verify Kubernetes Clusters
7. Verify Storage Classes
8. Build the Application Docker Image
9. Load Docker Image into Kind Clusters
10. Create Kubernetes Namespaces
11. Configure Database Credentials
12. Deploy Source PostgreSQL Database
13. Deploy Target PostgreSQL Database
14. Deploy Source Application
15. Run Pre-Migration Assessment
16. Run Kubernetes API Deprecation Scan
17. Execute Cluster Migration
18. Verify Source and Target Workloads
19. Access the Target Application
20. Access Application Using EC2 Public IP
21. Validate the Migration
22. Generate Migration Report
23. Final Verification
24. Cleanup
25. Troubleshooting

---

## 1. Project Overview

ClusterShift performs a controlled migration between two independent Kubernetes clusters.

| Component | Source Cluster | Target Cluster |
|---|---|---|
| Cluster Name | clustershift-source | clustershift-target |
| Kubernetes Version | v1.36.4 | v1.37.0 |
| Cluster Context | kind-clustershift-source | kind-clustershift-target |
| Application | ClusterShift | ClusterShift |
| Database | PostgreSQL 16 | PostgreSQL 16 |

### Migration Workflow

1. Create and configure source and target Kubernetes clusters.
2. Deploy PostgreSQL and the application on the source cluster.
3. Perform pre-migration health and compatibility checks.
4. Scan Kubernetes manifests for known deprecated APIs using Pluto.
5. Back up the source PostgreSQL database.
6. Restore the database on the target cluster.
7. Deploy the application on the target cluster.
8. Validate application and database connectivity.
9. Generate a migration report.

## 2. Prerequisites

Ensure the following tools are installed on your Ubuntu EC2 instance.

| Tool | Purpose |
|---|---|
| Git | Clone the project repository |
| Docker | Build the application image |
| Kind | Create Kubernetes clusters |
| kubectl | Manage Kubernetes resources |
| Pluto | Detect known deprecated Kubernetes APIs |
| curl | Test application endpoints |

### Verify installed tools

```bash
git --version
docker --version
kind version
kubectl version --client
```

Verify that Docker is running:

```bash
sudo systemctl status docker
```

If your user does not have Docker permissions, add it to the Docker group:

```bash
sudo usermod -aG docker $USER
newgrp docker
```

Install any missing tools using their official documentation:

- Docker: https://docs.docker.com/engine/install/ubuntu/
- Kind: https://kind.sigs.k8s.io/docs/user/quick-start/
- kubectl: https://kubernetes.io/docs/tasks/tools/
- Pluto: https://github.com/FairwindsOps/pluto/releases
- Git: https://git-scm.com/downloads

## 3. Clone the Repository

Clone the ClusterShift project:

```bash
git clone https://github.com/Irfan-devops1/ClusterShift-Kubernetes-Migration-Automation.git
```

Navigate into the project directory:

```bash
cd ClusterShift-Kubernetes-Migration-Automation
```

Verify the project structure:

```bash
ls -la
```

Expected project structure:

```text
ClusterShift-Kubernetes-Migration-Automation/
├── app/
│   ├── Dockerfile
│   ├── requirements.txt
│   └── src/
├── database/
│   ├── Dockerfile
│   └── init/
├── kubernetes/
│   ├── source/
│   └── target/
├── reports/
├── screenshots/
├── scripts/
├── .env.example
├── .gitignore
├── docker-compose.yml
├── LICENSE
└── README.md
```

## 4. Create Source Kubernetes Cluster

Create the source Kind cluster using Kubernetes version `v1.36.4`.

```bash
kind create cluster \
  --name clustershift-source \
  --image kindest/node:v1.36.4 \
  --wait 5m
```

This creates the source cluster and its Kubernetes context:

```text
kind-clustershift-source
```

## 5. Create Target Kubernetes Cluster

Create the target Kind cluster using Kubernetes version `v1.37.0`.

```bash
kind create cluster \
  --name clustershift-target \
  --image kindest/node:v1.37.0 \
  --wait 5m
```

This creates the target cluster and its Kubernetes context:

```text
kind-clustershift-target
```

## 6. Verify Kubernetes Clusters

List the Kind clusters:

```bash
kind get clusters
```

Expected output:

```text
clustershift-source
clustershift-target
```

Check Kubernetes nodes in the source cluster:

```bash
kubectl get nodes \
  --context kind-clustershift-source
```

Check Kubernetes nodes in the target cluster:

```bash
kubectl get nodes \
  --context kind-clustershift-target
```

Verify Kubernetes versions:

```bash
kubectl version --output=yaml \
  --context kind-clustershift-source
```

```bash
kubectl version --output=yaml \
  --context kind-clustershift-target
```

Confirm that the clusters are running the expected versions:

- Source: `v1.36.4`
- Target: `v1.37.0`

## 7. Verify Storage Classes

The PostgreSQL manifests use a `standard` StorageClass with a 1Gi PersistentVolumeClaim.

Check the source cluster:

```bash
kubectl get storageclass \
  --context kind-clustershift-source
```

Check the target cluster:

```bash
kubectl get storageclass \
  --context kind-clustershift-target
```

Ensure both clusters have a compatible storage provisioner and the `standard` StorageClass before deploying PostgreSQL.

## 8. Build the Application Docker Image

Build the ClusterShift application image from the application Dockerfile.

Run this command from the project root:

```bash
docker build \
  -t clustershift-app:v1.0.0 \
  -f app/Dockerfile app
```

Verify the image:

```bash
docker images | grep clustershift-app
```

## 9. Load Docker Image into Kind Clusters

Kind uses its own container runtime. Load the locally built image into both clusters.

Load the image into the source cluster:

```bash
kind load docker-image clustershift-app:v1.0.0 \
  --name clustershift-source
```

Load the image into the target cluster:

```bash
kind load docker-image clustershift-app:v1.0.0 \
  --name clustershift-target
```

The Kubernetes application manifests use:

```yaml
image: clustershift-app:v1.0.0
imagePullPolicy: IfNotPresent
```

This allows the clusters to use the locally loaded image.

## 10. Create Kubernetes Namespaces

Create the `clustershift` namespace in the source cluster:

```bash
kubectl create namespace clustershift \
  --context kind-clustershift-source
```

Create the same namespace in the target cluster:

```bash
kubectl create namespace clustershift \
  --context kind-clustershift-target
```

Verify both namespaces:

```bash
kubectl get namespaces \
  --context kind-clustershift-source
```

```bash
kubectl get namespaces \
  --context kind-clustershift-target
```

## 11. Configure Database Credentials

The project uses PostgreSQL credentials stored in Kubernetes Secrets.

First, create your local environment file:

```bash
cp .env.example .env
```

Edit the file:

```bash
vim .env
```

Set a strong database password using the variable expected by the project:

```env
DB_PASSWORD=YourStrongDatabasePassword
```

Save the file.

**Important:** Never commit `.env` to GitHub. The project uses `.gitignore` to exclude this file.

Make the project scripts executable:

```bash
chmod +x scripts/*.sh
```

Run the database secret creation script:

```bash
./scripts/create-db-secrets.sh
```

This creates the `clustershift-db-secret` Kubernetes Secret in both clusters.

Verify the source secret:

```bash
kubectl get secret clustershift-db-secret \
  -n clustershift \
  --context kind-clustershift-source
```

Verify the target secret:

```bash
kubectl get secret clustershift-db-secret \
  -n clustershift \
  --context kind-clustershift-target
```

## 12. Deploy Source PostgreSQL Database

Deploy PostgreSQL on the source cluster:

```bash
kubectl apply -f kubernetes/source/database.yaml \
  --context kind-clustershift-source
```

Check the source database pods:

```bash
kubectl get pods -n clustershift \
  --context kind-clustershift-source
```

Wait for PostgreSQL to become ready:

```bash
kubectl rollout status deployment/clustershift-postgres \
  -n clustershift \
  --context kind-clustershift-source \
  --timeout=180s
```

Verify the PostgreSQL service:

```bash
kubectl get svc -n clustershift \
  --context kind-clustershift-source
```

## 13. Deploy Target PostgreSQL Database

Deploy PostgreSQL on the target cluster:

```bash
kubectl apply -f kubernetes/target/database.yaml \
  --context kind-clustershift-target
```

Wait for the target PostgreSQL deployment:

```bash
kubectl rollout status deployment/clustershift-postgres \
  -n clustershift \
  --context kind-clustershift-target \
  --timeout=180s
```

Verify target database resources:

```bash
kubectl get all -n clustershift \
  --context kind-clustershift-target
```

The target database should be ready to receive the restored database backup.

## 14. Deploy Source Application

Deploy the application on the source cluster:

```bash
kubectl apply -f kubernetes/source/app.yaml \
  --context kind-clustershift-source
```

Wait for the application deployment:

```bash
kubectl rollout status deployment/clustershift-app \
  -n clustershift \
  --context kind-clustershift-source \
  --timeout=180s
```

Verify source application pods:

```bash
kubectl get pods -n clustershift \
  --context kind-clustershift-source
```

Verify the application service:

```bash
kubectl get svc -n clustershift \
  --context kind-clustershift-source
```

## 15. Run Pre-Migration Assessment

Run the pre-upgrade assessment script:

```bash
./scripts/pre-upgrade-check.sh
```

This script checks the source and target clusters for conditions such as:

- Kubernetes cluster connectivity.
- Kubernetes node readiness.
- Kubernetes version information.
- Workload and pod status.
- Database deployment readiness.
- Migration prerequisites.

Resolve any failed checks before continuing.

## 16. Run Kubernetes API Deprecation Scan

Run the Pluto-based API compatibility scan:

```bash
./scripts/check-api-deprecations.sh
```

The scan checks the project Kubernetes manifests for known deprecated or removed Kubernetes API versions.

Review the results before migration.

**Note:** Pluto detects known API deprecations. It does not guarantee complete application or Kubernetes runtime compatibility.

## 17. Execute Cluster Migration

Once the pre-migration checks and API scan are complete, execute the migration:

```bash
./scripts/migrate-cluster.sh
```

The migration script performs the following operations:

1. Checks source and target cluster connectivity.
2. Verifies source application readiness.
3. Verifies PostgreSQL readiness on both clusters.
4. Checks that the target application and database are in the expected initial state.
5. Scales down the source application.
6. Creates a PostgreSQL database backup from the source.
7. Restores the database backup on the target.
8. Deploys the application on the target cluster.
9. Waits for the target application rollout.
10. Performs a target application health check.
11. Attempts to restore the source application workload if migration fails after source quiescence.

The generated database backup is stored under:

```text
database/backups/
```

**Important:** Run this migration against a fresh target environment. The script expects the target application and database to be in their initial migration-ready state. It is not designed to repeat the migration over an already populated target database.

## 18. Verify Source and Target Workloads

Check the source cluster:

```bash
kubectl get pods -n clustershift \
  --context kind-clustershift-source
```

Check the target cluster:

```bash
kubectl get pods -n clustershift \
  --context kind-clustershift-target
```

Check target deployments:

```bash
kubectl get deployments -n clustershift \
  --context kind-clustershift-target
```

Check target services:

```bash
kubectl get services -n clustershift \
  --context kind-clustershift-target
```

After successful migration, the target application should be running and the source application should remain scaled down.

## 19. Access the Target Application

Start port forwarding to the target application service:

```bash
kubectl port-forward --address 127.0.0.1 \
  svc/clustershift-app 5002:80 \
  -n clustershift \
  --context kind-clustershift-target
```

Keep this command running in a separate terminal.

Open another terminal and test the application.

### Application URL

```text
http://localhost:5002
```

### Health Endpoint

```bash
curl http://localhost:5002/health
```

Expected response:

```json
{
  "status": "healthy"
}
```

### Database Endpoint

```bash
curl http://localhost:5002/database
```

### Application Endpoint

```bash
curl http://localhost:5002
```

The application response should identify the target cluster:

```text
clustershift-target
```

## 20. Access Application Using EC2 Public IP

To access the application from an external browser using your EC2 public IP, stop the previous port-forward command and restart it with `--address 0.0.0.0`.

```bash
kubectl port-forward --address 0.0.0.0 \
  svc/clustershift-app 5002:80 \
  -n clustershift \
  --context kind-clustershift-target
```

Keep this command running.

### Access using localhost

```text
http://localhost:5002
```

### Access using EC2 Public IP

```text
http://<EC2-PUBLIC-IP>:5002
```

For example:

```text
http://13.232.100.50:5002
```

Replace the example IP with your actual EC2 public IPv4 address.

### EC2 Security Group Configuration

If you need external browser access, configure the EC2 Security Group:

| Setting | Value |
|---|---|
| Type | Custom TCP |
| Protocol | TCP |
| Port Range | 5002 |
| Source | Your public IP address/32 |

Avoid exposing port `5002` to `0.0.0.0/0`.

**Security note:** Binding port forwarding to `0.0.0.0` makes the forwarded service listen on all network interfaces. Restrict inbound access in the EC2 Security Group. For safer access, use SSH tunneling and keep port forwarding bound to `127.0.0.1`.

## 21. Validate the Migration

Keep the target port-forward running on `localhost:5002`.

In another terminal, navigate to the project directory:

```bash
cd ~/ClusterShift-Kubernetes-Migration-Automation
```

Run the migration validation script:

```bash
./scripts/validate-migration.sh
```

The validation script checks the target application and database after migration.

Review the output and resolve any validation failures.

## 22. Generate Migration Report

Generate the migration report:

```bash
./scripts/generate-migration-report.sh
```

The report collects information about:

- Migration details.
- Source and target Kubernetes versions.
- Pre-migration assessment.
- API deprecation scan.
- Database backup and restoration.
- Source and target workload status.
- Database record verification.
- Application validation.

Reports are generated under:

```text
reports/
```

List generated reports:

```bash
ls -lh reports/
```

Read the latest report by using its filename:

```bash
cat reports/migration-report-YYYYMMDD-HHMMSS.md
```

Replace the example filename with the actual report filename.

## 23. Final Verification

### Verify Kind clusters

```bash
kind get clusters
```

### Verify source cluster

```bash
kubectl get nodes \
  --context kind-clustershift-source

kubectl get pods -n clustershift \
  --context kind-clustershift-source
```

### Verify target cluster

```bash
kubectl get nodes \
  --context kind-clustershift-target

kubectl get pods -n clustershift \
  --context kind-clustershift-target
```

### Verify target application

```bash
curl http://localhost:5002
curl http://localhost:5002/health
curl http://localhost:5002/database
```

### Verify persistent volumes

```bash
kubectl get pvc -n clustershift \
  --context kind-clustershift-source

kubectl get pvc -n clustershift \
  --context kind-clustershift-target
```

### Verify generated artifacts

```bash
ls -lh database/backups/
ls -lh reports/
```

At this stage, the migration workflow and its generated artifacts should be available for review.

## 24. Cleanup

**Warning:** The following commands permanently delete the two Kind clusters and their workloads and persistent data.

Only execute them when you no longer need the lab environment.

Delete the source cluster:

```bash
kind delete cluster --name clustershift-source
```

Delete the target cluster:

```bash
kind delete cluster --name clustershift-target
```

Verify:

```bash
kind get clusters
```

Optionally remove the local Docker image:

```bash
docker rmi clustershift-app:v1.0.0
```

Do not delete your local database backups or migration reports unless you no longer need them.

## 25. Troubleshooting

| Issue | Possible Cause | Suggested Resolution |
|---|---|---|
| Kind cluster creation fails | Insufficient resources or Docker issue | Check Docker status and available memory |
| Kubernetes node is NotReady | Cluster initialization is incomplete | Check Kind node containers and wait for readiness |
| ImagePullBackOff | Application image is unavailable | Rebuild and load the image into the relevant Kind cluster |
| PostgreSQL pod is Pending | StorageClass or PVC issue | Verify the `standard` StorageClass and PVC status |
| PostgreSQL pod is not Ready | Secret or database configuration issue | Verify `clustershift-db-secret` and pod logs |
| Application pod is not Ready | Image or database connectivity issue | Inspect application logs and environment configuration |
| Pluto scan fails | Missing Pluto installation or scan findings | Install Pluto and review scan output |
| Migration script fails | Target environment is not in its expected initial state | Inspect source and target deployments and database state |
| Application is inaccessible | Port-forward is stopped or incorrect | Restart port forwarding and check the service |
| EC2 public IP is inaccessible | Security Group does not allow port 5002 | Add a restricted inbound TCP rule for port 5002 |
| Validation fails | Target port-forward is not running | Start port forwarding on `localhost:5002` |

Useful diagnostic commands:

```bash
kubectl get pods -n clustershift \
  --context kind-clustershift-source

kubectl get pods -n clustershift \
  --context kind-clustershift-target
```

```bash
kubectl describe pods -n clustershift \
  --context kind-clustershift-target
```

```bash
kubectl logs deployment/clustershift-app \
  -n clustershift \
  --context kind-clustershift-target
```

---

## Important Project Notes

- ClusterShift demonstrates cross-cluster migration between two independent Kind clusters. It does not perform an in-place upgrade of a single Kubernetes cluster.
- PostgreSQL data is transferred through a database backup and restoration process, not live database replication.
- Application cutover is controlled by scaling down the source workload and deploying the target workload.
- The project does not claim zero-downtime migration or automated production traffic switching.
- Pluto scans known deprecated and removed Kubernetes APIs; it does not guarantee complete compatibility.
- The rollback logic attempts to restore the source application workload after a migration failure. It does not automatically reverse database data already restored on the target.
- This is a hands-on Kubernetes lab environment, not a production EKS migration implementation.

## Author

**Irfan Ahmad**

AWS DevOps Engineer | Kubernetes | Docker | CI/CD | GitOps | DevSecOps

GitHub: https://github.com/Irfan-devops1

Project Repository: https://github.com/Irfan-devops1/ClusterShift-Kubernetes-Migration-Automation

---

**ClusterShift – Kubernetes Cluster Upgrade & Migration Automation**

*Automating Kubernetes migration workflows through assessment, compatibility scanning, database backup and restoration, controlled application cutover, and post-migration validation.*
