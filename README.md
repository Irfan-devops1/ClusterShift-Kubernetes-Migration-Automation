# ClusterShift – Kubernetes Cluster Upgrade & Migration Automation

A hands-on DevOps project demonstrating Kubernetes workload and database migration between two independent Kubernetes clusters running different Kubernetes versions.

ClusterShift automates the migration workflow through shell scripts, Kubernetes manifests, PostgreSQL backup and restoration, API deprecation scanning, application validation, and automated migration reporting.

## Project Overview

The project demonstrates how an application and its PostgreSQL database can be migrated from an older Kubernetes environment to a separate environment running a newer Kubernetes version.

**Source Environment**
- Kubernetes: v1.36.4
- Cluster: `clustershift-source`
- Context: `kind-clustershift-source`

**Target Environment**
- Kubernetes: v1.37.0
- Cluster: `clustershift-target`
- Context: `kind-clustershift-target`

**Migration Approach:** Controlled cross-cluster migration using database backup and restoration, followed by application deployment and validation.

## 1. Project Architecture

The architecture consists of two independent Kubernetes clusters:

- The source cluster hosts the original Flask application and PostgreSQL database.
- The target cluster hosts the migrated application and restored PostgreSQL database.
- Shell automation scripts perform assessment, backup, restoration, migration, validation, and reporting.
- Pluto scans Kubernetes manifests for known deprecated APIs.

![ClusterShift Project Architecture](screenshots/00-clustershift-project-architecture.png)

### Live Application – Source to Target

The application is deployed in both environments. Following the controlled cutover, the target cluster serves the application.

![Live ClusterShift Application](screenshots/01-live-clustershift-application-source-to-target.png)

## 2. Technology Stack

| Category | Technology |
|---|---|
| Cloud | AWS EC2 |
| Operating System | Ubuntu |
| Containers | Docker |
| Orchestration | Kubernetes |
| Kubernetes Environment | Kind |
| Database | PostgreSQL 16 |
| Application | Python, Flask, Gunicorn |
| API Deprecation Scanner | Pluto |
| Automation | Bash Shell Scripting |
| Validation | kubectl, curl, PostgreSQL |
| Version Control | Git, GitHub |

## 3. Installation Guide

For complete step-by-step instructions to install, configure, deploy, and execute ClusterShift, refer to the **[Installation and Deployment Guide](INSTALLATION-GUIDE.md)**.

The guide covers:

- Prerequisites and tool installation
- Source and target Kind cluster setup
- Docker image build and deployment
- PostgreSQL configuration
- Kubernetes migration execution
- Application access through localhost and EC2 public IP
- Migration validation and report generation

## 4. Project Structure

```text
ClusterShift-Lab/
├── app/
│   └── src/
│       └── app.py
├── database/
│   ├── init/
│   │   └── 01-init.sql
│   └── backups/
├── kubernetes/
│   ├── source/
│   │   ├── app.yaml
│   │   └── database.yaml
│   └── target/
│       ├── app.yaml
│       └── database.yaml
├── scripts/
│   ├── backup-database.sh
│   ├── check-api-deprecations.sh
│   ├── create-db-secrets.sh
│   ├── generate-migration-report.sh
│   ├── migrate-cluster.sh
│   ├── pre-upgrade-check.sh
│   ├── restore-database.sh
│   ├── validate-migration.sh
│   └── ...
├── reports/
├── screenshots/
├── .env.example
├── .gitignore
├── Dockerfile
├── docker-compose.yml
├── INSTALLATION-GUIDE.md
└── README.md
```

## 5. Implementation Workflow

### Step 1 – Create and Verify Kubernetes Clusters

Created two separate Kind clusters with different Kubernetes versions to simulate a migration from an older environment to a newer environment.

The source and target contexts are used independently so that commands and workloads can be managed in the correct cluster.

**Verification commands:**

```bash
kind get clusters

kubectl get nodes --context kind-clustershift-source

kubectl get nodes --context kind-clustershift-target
```

**Expected environment:**

| Cluster | Kubernetes Version |
|---|---|
| Source | v1.36.4 |
| Target | v1.37.0 |

**Screenshot – Kubernetes Cluster Versions**

![Kubernetes Cluster Versions](screenshots/02-cluster-versions.png)

### Step 2 – Pre-Migration Assessment

Implemented `pre-upgrade-check.sh` to verify whether both clusters are in a suitable state before beginning migration.

The script performs the following checks:

- Source and target cluster connectivity.
- Kubernetes node versions.
- Node readiness.
- Pod status and health.
- Deployment readiness.
- Persistent Volume Claim status.
- Kubernetes API service availability.
- API deprecation scan integration.

**Command:**

```bash
./scripts/pre-upgrade-check.sh
```

**Latest assessment result:**

- Passed checks: 16
- Failed checks: 0
- Warnings: 0

**Screenshot – Pre-Migration Assessment**

![Pre-Migration Assessment](screenshots/03-pre-upgrade-assessment.png)

### Step 3 – Kubernetes API Deprecation Detection

Integrated Pluto to scan Kubernetes manifests for deprecated and removed API versions against the target Kubernetes version.

The automation scans both source and target manifest directories.

This helps identify API compatibility issues that should be addressed before migration.

**Command:**

```bash
./scripts/check-api-deprecations.sh
```

**Latest scan result:**

- Source manifest scan: Passed
- Target manifest scan: Passed
- Warnings: 0
- Failed scans: 0

**Screenshot – Pluto API Deprecation Scan**

![API Deprecation Detection](screenshots/04-api-deprecation-scan.png)

### Step 4 – PostgreSQL Database Backup

Implemented `backup-database.sh` to back up the PostgreSQL database running in the source cluster.

The script:

1. Checks source PostgreSQL deployment availability.
2. Executes PostgreSQL `pg_dump`.
3. Creates a timestamped SQL backup.
4. Verifies that the backup file exists and is not empty.

The generated backup is stored locally under `database/backups/`.

**Command:**

```bash
./scripts/backup-database.sh
```

Database backup files are excluded from Git to avoid committing database contents.

**Screenshot – Database Backup**

![PostgreSQL Database Backup](screenshots/05-database-backup.png)

### Step 5 – Restore Database on Target Cluster

Implemented `restore-database.sh` to restore the database backup into PostgreSQL running in the target cluster.

The restoration process:

1. Validates the backup file.
2. Checks target PostgreSQL availability.
3. Checks whether the target database already contains the migration table.
4. Prevents restoration if existing target data could be overwritten.
5. Restores the database using PostgreSQL `psql`.

**Command:**

```bash
./scripts/restore-database.sh <backup-file>
```

Replace `<backup-file>` with the actual backup filename generated in the previous step.

**Screenshot – Database Restoration**

![PostgreSQL Database Restoration](screenshots/06-database-restoration.png)

### Step 6 – Execute Controlled Application Migration

Implemented `migrate-cluster.sh` to orchestrate the migration workflow.

The script coordinates:

1. Source and target cluster preflight checks.
2. Source application readiness checks.
3. Target PostgreSQL readiness checks.
4. Source application scale-down.
5. Source database backup.
6. Target database restoration.
7. Target application deployment.
8. Application rollout verification.
9. Target application endpoint validation.

The migration follows a controlled cutover model: the source application is scaled down and the target application is brought online.

**Command:**

```bash
./scripts/migrate-cluster.sh
```

**Screenshot – Migration Execution**

![Controlled Migration Execution](screenshots/07-migration-execution.png)

### Step 7 – Verify Source and Target Workloads

After migration, verified application and database workloads in both Kubernetes clusters.

**Expected final state:**

| Component | Source Cluster | Target Cluster |
|---|---:|---:|
| Application replicas | 0 | 2 |
| PostgreSQL replicas | 1 | 1 |

The source application remains scaled down, while the target application runs with two ready replicas.

**Verification commands:**

```bash
kubectl get pods -n clustershift \
  --context kind-clustershift-source

kubectl get pods -n clustershift \
  --context kind-clustershift-target

kubectl get deployments,services -n clustershift \
  --context kind-clustershift-target
```

**Screenshot – Source and Target Workload Status**

![Source and Target Workload Status](screenshots/08-source-target-workload-status.png)

**Additional Screenshot – Kubernetes Workloads and Services**

![Kubernetes Workloads and Services](screenshots/14-cluster-workloads-and-services.png)

### Step 8 – Verify Database Consistency

Verified that the database records were successfully restored from the source PostgreSQL database to the target PostgreSQL database.

The verification includes:

- Comparing source and target record counts.
- Comparing complete database record contents.
- Checking record values and timestamps.
- Confirming that the restored data matches the source data.

**Latest verification result:**

| Database | Records |
|---|---:|
| Source PostgreSQL | 2 |
| Target PostgreSQL | 2 |
| Record comparison | Passed |

**Screenshot – Database Verification**

![Database Record Verification](screenshots/09-database-verification.png)

### Step 9 – Validate Migrated Application

Implemented `validate-migration.sh` to validate the final application and database state after migration.

The script checks:

- Source application is scaled down.
- Target application has two ready replicas.
- Source and target database record counts match.
- Database contents match.
- Target application responds successfully.
- Health endpoint returns a healthy status.
- Database connectivity endpoint confirms the connection.

**Command:**

```bash
./scripts/validate-migration.sh
```

**Application endpoints verified:**

| Endpoint | Validation |
|---|---|
| `/` | Application response |
| `/health` | Health status |
| `/database` | PostgreSQL connectivity |

**Screenshot – Application Validation**

![Application Validation](screenshots/10-application-validation.png)

**Screenshot – Live Application Health Check**

![Application Health Check](screenshots/15-live-health-check.png)

**Screenshot – Live Database Connectivity**

![Database Connectivity Check](screenshots/16-live-database-check.png)

### Step 10 – Verify Persistent Volumes

Verified Persistent Volume and Persistent Volume Claim resources associated with the database workloads.

This confirms the storage resources used by the database deployments are present and their claim status can be inspected.

**Verification command:**

```bash
kubectl get pv

kubectl get pvc -n clustershift \
  --context kind-clustershift-source

kubectl get pvc -n clustershift \
  --context kind-clustershift-target
```

**Screenshot – Persistent Volume Verification**

![Persistent Volume Verification](screenshots/17-persistent-volumes.png)

### Step 11 – Generate Automated Migration Report

Implemented `generate-migration-report.sh` to produce a Markdown report containing the migration execution and verification results.

The report includes:

- Migration metadata.
- Source and target Kubernetes versions.
- Pre-migration assessment results.
- API deprecation scan results.
- Source and target workload status.
- Database record comparison.
- Target application validation.
- Backup information.
- Overall migration result.

**Command:**

```bash
./scripts/generate-migration-report.sh
```

**Generated report:**

```text
reports/migration-report-20261203-083049.md
```

**Screenshot – Migration Report Overview**

![Migration Report Overview](screenshots/11-migration-report-1.png)

**Screenshot – Assessment and Workload Results**

![Migration Report Assessment](screenshots/12-migration-report-2.png)

**Screenshot – Validation and Final Summary**

![Migration Report Summary](screenshots/13-migration-report-3.png)

## 6. Latest Migration Results

The following results were verified in the latest successful migration report.

| Validation | Result |
|---|---|
| Source Kubernetes Version | v1.36.4 |
| Target Kubernetes Version | v1.37.0 |
| Pre-Migration Checks | 16 Passed |
| Failed Assessment Checks | 0 |
| API Deprecation Scans | 2 Passed |
| API Scan Warnings | 0 |
| Source Application Replicas | 0 |
| Target Application Replicas | 2 |
| Source PostgreSQL Replicas | 1 |
| Target PostgreSQL Replicas | 1 |
| Source Database Records | 2 |
| Target Database Records | 2 |
| Database Content Comparison | Passed |
| Application Health Check | Passed |
| Database Connectivity | Passed |
| Overall Migration Status | SUCCESSFUL |

## 7. Running the Project

### Prerequisites

Install and configure:

- Docker
- Kind
- kubectl
- Helm (if required by your environment)
- Python application dependencies
- Pluto
- Git
- Two Kubernetes clusters configured with the expected contexts

### Clone the Repository

```bash
git clone https://github.com/Irfan-devops1/ClusterShift-Kubernetes-Migration-Automation.git

cd ClusterShift-Kubernetes-Migration-Automation
```

### Configure Database Credentials

```bash
cp .env.example .env

vim .env
```

Set a secure database password in the `.env` file.

### Create Kubernetes Database Secrets

```bash
chmod +x scripts/*.sh

./scripts/create-db-secrets.sh
```

### Run Assessment

```bash
./scripts/pre-upgrade-check.sh
```

### Run API Deprecation Scan

```bash
./scripts/check-api-deprecations.sh
```

### Execute Migration

Run the migration only when the source application is running and the target environment is in a clean migration-ready state.

```bash
./scripts/migrate-cluster.sh
```

### Validate and Generate Report

The validation and report scripts expect the target application to be accessible through the configured local port-forward on port `5002`.

```bash
./scripts/validate-migration.sh

./scripts/generate-migration-report.sh
```

## 8. Important Implementation Notes and Limitations

- This project demonstrates migration between two independent Kind clusters, not an in-place Kubernetes cluster upgrade.
- Database transfer uses backup and restoration, not live replication.
- The application uses a controlled cutover, with the source application scaled down and the target application serving requests.
- The implementation does not claim zero-downtime migration or production traffic switching.
- Pluto checks known Kubernetes API deprecations in manifests; it does not guarantee complete API or runtime compatibility.
- Rollback restores the source application workload if a migration failure occurs after source quiescence. It does not automatically reverse database changes already restored on the target.
- Kind is used for this lab.

## 9. Security Considerations

- Database credentials are stored in a local `.env` file.
- `.env` and database backup files are excluded from Git.
- `.env.example` contains only a placeholder password.
- Kubernetes database Secrets are created through an automation script.
- Kubernetes Secrets are base64-encoded by default; base64 encoding alone is not encryption at rest.
- Production environments should use appropriate secret management, encryption, and access controls.
- Review Git history, screenshots, and configuration files for sensitive information before making the repository public.

## 10. Author

**Irfan Ahmad**  
DevOps Engineer

GitHub: [Irfan-devops1](https://github.com/Irfan-devops1)

Project Repository: [ClusterShift – Kubernetes Cluster Upgrade & Migration Automation](https://github.com/Irfan-devops1/ClusterShift-Kubernetes-Migration-Automation)
