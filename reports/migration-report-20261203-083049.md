# ClusterShift Migration Report

## 1. Migration Information

| Field | Details |
|---|---|
| Project | ClusterShift |
| Date | 2026-12-03 08:30:51 |
| Source Cluster | kind-clustershift-source |
| Target Cluster | kind-clustershift-target |
| Kubernetes Namespace | clustershift |
| Migration Status | SUCCESSFUL |

## 2. Kubernetes Version Information

| Cluster | Kubernetes Node Version |
|---|---|
| Source Cluster | v1.36.4 |
| Target Cluster | v1.37.0 |

## 3. Pre-Upgrade Assessment

| Assessment | Result |
|---|---|
| Overall Pre-Upgrade Assessment | PASSED |
| Passed Checks | 16 |
| Failed Checks | 0 |
| Warnings | 0 |

## 4. API Deprecation Assessment

| Assessment | Result |
|---|---|
| API Compatibility Scan | PASSED |
| Passed Manifest Scans | 2 |
| Warnings | 0 |
| Failed Scans | 0 |
| Target Kubernetes Version | v1.37.0 |
| Tool | Pluto |

## 5. Cluster Workload Status

| Component | Source Cluster | Target Cluster |
|---|---:|---:|
| Application Ready Replicas | 0 | 2 |
| PostgreSQL Ready Replicas | 1 | 1 |

## 6. Database Migration Verification

| Verification | Result |
|---|---|
| Source Database Records | 2 |
| Target Database Records | 2 |
| Database Record Counts Match | YES |
| Complete Database Records Match | YES |

## 7. Target Application Validation

| Validation Test | Result |
|---|---|
| Target Application Response | PASS |
| Application Health Endpoint | PASS |
| Target Database Connectivity | PASS |

## 8. Database Backup Information

| Field | Details |
|---|---|
| Latest Backup | database/backups/clustershift-full-20261203-063117.sql |
| Backup Directory | database/backups/ |

## 9. Migration Summary

The ClusterShift migration lab demonstrates application and database
migration between two independent Kubernetes clusters.

The pre-upgrade assessment checks cluster health, node versions,
workload readiness, storage status, and API compatibility.

Pluto scans the source and target Kubernetes manifests for known
deprecated APIs against the target Kubernetes version.

The source application is scaled down after the migration cutover,
while the target application remains operational.

PostgreSQL data is backed up from the source cluster and restored
to the target cluster.

Database record counts and complete record contents are compared
to verify data consistency.

The target application is checked for application availability,
health status, and database connectivity.

## 10. Final Result

Migration Status: **SUCCESSFUL**

Pre-Upgrade Assessment: **PASSED**

API Compatibility Scan: **PASSED**

This report reflects the cluster and application state at the
time of report generation.
