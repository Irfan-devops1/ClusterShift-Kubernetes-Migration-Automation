# ClusterShift – Kubernetes Cluster Upgrade & Migration Automation

ClusterShift is a hands-on DevOps lab that automates application and PostgreSQL database migration between two independent Kubernetes clusters running different Kubernetes versions.

The project demonstrates pre-migration health checks, deprecated API detection, database backup and restoration, controlled application cutover, and post-migration validation.

## Architecture

The lab uses two independent Kind clusters:

| Component | Source Cluster | Target Cluster |
|---|---|---|
| Cluster Name | clustershift-source | clustershift-target |
| Kubernetes Node Version | v1.36.4 | v1.37.0 |
| Application Replicas | 0 after cutover | 2 |
| PostgreSQL Replicas | 1 | 1 |
| Namespace | clustershift | clustershift |

### Migration Architecture

- **Source Cluster:** Hosts the original Flask application and PostgreSQL database.
- **Target Cluster:** Receives the restored database and application deployment.
- **Application:** Flask application running with Gunicorn.
- **Database:** PostgreSQL 16.
- **Container Runtime:** Docker.
- **Local Kubernetes Environment:** Kind.

## Technology Stack

- AWS EC2
- Ubuntu
- Docker
- Docker Compose
- Kubernetes
- Kind
- kubectl
- PostgreSQL
- Python Flask
- Gunicorn
- Bash Scripting
- Pluto

## Project Structure

```text
ClusterShift-Lab/
├── app/
│   ├── Dockerfile
│   ├── requirements.txt
│   └── src/
│       └── app.py
├── database/
│   ├── Dockerfile
│   ├── backups/
│   └── init/
│       └── 01-init.sql
├── kubernetes/
│   ├── source/
│   │   ├── app.yaml
│   │   ├── database.yaml
│   │   └── namespace.yaml
│   └── target/
│       ├── app.yaml
│       └── database.yaml
├── reports/
│   └── migration-report-20261203-083049.md
├── screenshots/
├── scripts/
│   ├── backup-database.sh
│   ├── check-api-deprecations.sh
│   ├── create-db-secrets.sh
│   ├── generate-migration-report.sh
│   ├── migrate-cluster.sh
│   ├── pre-upgrade-check.sh
│   ├── restore-database.sh
│   └── validate-migration.sh
├── .env.example
├── .gitignore
├── docker-compose.yml
└── README.md
```

## Project Workflow

### 1. Pre-Migration Assessment

The pre-upgrade assessment script checks:

- Source and target cluster connectivity.
- Kubernetes node versions.
- Node readiness.
- Pod health.
- Deployment readiness.
- Persistent Volume Claim status.
- Kubernetes API service status.
- Deprecated API usage in Kubernetes manifests.

### 2. API Deprecation Detection

Pluto scans the source and target Kubernetes manifests against the target Kubernetes version.

The assessment identifies known deprecated or removed Kubernetes APIs in the scanned manifests.

### 3. Database Backup

The source PostgreSQL database is backed up using `pg_dump`.

The generated SQL backup is used for restoration into the target cluster.

### 4. Database Restoration

The database backup is restored into PostgreSQL running in the target cluster.

The restoration script checks whether the target database already contains migration records to prevent accidental overwriting.

### 5. Application Migration

The migration automation performs a controlled cutover:

1. Checks source and target cluster readiness.
2. Verifies the target database is ready and suitable for restoration.
3. Scales down the source application.
4. Creates a PostgreSQL backup.
5. Restores database records into the target cluster.
6. Deploys the application in the target cluster.
7. Waits for the target application rollout.
8. Starts a temporary port-forward for validation.
9. Executes post-migration validation.

### 6. Post-Migration Validation

The validation script checks:

- Source application is scaled down.
- Target application has two ready replicas.
- Source and target PostgreSQL databases are available.
- Database record counts match.
- Complete database record contents match.
- Target application responds successfully.
- Application health endpoint works.
- Target database connectivity works.

### 7. Migration Report

A Markdown report is generated containing:

- Migration details.
- Kubernetes node versions.
- Pre-upgrade assessment results.
- Pluto scan results.
- Workload status.
- Database verification.
- Application validation.
- Backup information.
- Final migration status.

## Prerequisites

Install or configure the following tools on the Ubuntu host:

- Docker
- Docker Compose
- Kind
- kubectl
- Helm (if required for your environment)
- Pluto
- Git
- curl

You need two running Kind clusters configured with the contexts:

```text
kind-clustershift-source
kind-clustershift-target
```

## Configuration

Clone the repository:

```bash
git clone <YOUR-GITHUB-REPOSITORY-URL>
cd ClusterShift-Lab
```

Create the local environment file:

```bash
cp .env.example .env
vim .env
```

Set a secure PostgreSQL password:

```env
DB_PASSWORD=replace_with_a_secure_password
```

Create the Kubernetes database secrets:

```bash
chmod +x scripts/*.sh
./scripts/create-db-secrets.sh
```

The `.env` file and SQL backups are excluded from Git through `.gitignore`.

## Running the Migration

First, verify that both clusters are available:

```bash
kind get clusters
```

Check their Kubernetes node versions:

```bash
kubectl get nodes --context kind-clustershift-source
kubectl get nodes --context kind-clustershift-target
```

Run the pre-upgrade assessment:

```bash
./scripts/pre-upgrade-check.sh
```

Run the database backup independently when needed:

```bash
./scripts/backup-database.sh
```

Run the migration automation:

```bash
./scripts/migrate-cluster.sh
```

The migration script performs the backup, restoration, deployment, cutover, and validation workflow.

## Manual Validation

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

Check the target application through its configured port-forward:

```bash
curl http://localhost:5002/
curl http://localhost:5002/health
curl http://localhost:5002/database
```

Run the validation script:

```bash
./scripts/validate-migration.sh
```

Generate a migration report:

```bash
./scripts/generate-migration-report.sh
```

## Latest Migration Results

The latest successful migration report is available at:

`reports/migration-report-20261203-083049.md`

| Assessment | Result |
|---|---|
| Source Kubernetes Node Version | v1.36.4 |
| Target Kubernetes Node Version | v1.37.0 |
| Pre-Upgrade Checks Passed | 16 |
| Pre-Upgrade Checks Failed | 0 |
| Pluto Manifest Scans Passed | 2 |
| Pluto Warnings | 0 |
| Source Application Ready Replicas | 0 |
| Target Application Ready Replicas | 2 |
| Source Database Records | 2 |
| Target Database Records | 2 |
| Complete Database Records Match | Yes |
| Target Application Validation | Passed |
| Target Database Connectivity | Passed |
| Migration Status | SUCCESSFUL |

## Screenshots

Project screenshots will be added to the `screenshots/` directory to demonstrate:

- Source and target Kind clusters.
- Kubernetes node versions.
- Pre-upgrade assessment.
- Pluto API deprecation scans.
- Database backup and restoration.
- Migration execution.
- Post-migration validation.
- Target application responses.
- Generated migration report.

## Important Implementation Notes

- This project demonstrates migration between two independent Kind clusters, not an in-place Kubernetes upgrade.
- The source application is scaled down during the controlled cutover; this is not a zero-downtime migration.
- Database backup and restoration are used rather than live database replication.
- Pluto checks known deprecated APIs in the scanned manifests; it does not guarantee complete Kubernetes API compatibility.
- The project is a hands-on migration lab and is not presented as a production-ready migration platform.
- The migration rollback preserves restored target database data; it does not reverse database restoration.

## Security

- PostgreSQL credentials are provided through a local `.env` file.
- Kubernetes database Secrets are created by `scripts/create-db-secrets.sh`.
- Environment files and SQL backups are excluded from Git.
- Use secure credentials in your own environment.
- Kubernetes Secrets are not automatically encrypted merely because they are stored as Secret resources.

## Author

**Irfan Ahmad**

GitHub: [Irfan-devops1](https://github.com/Irfan-devops1)
