CREATE TABLE IF NOT EXISTS migration_records (
    id SERIAL PRIMARY KEY,
    application_name VARCHAR(100) NOT NULL,
    source_cluster VARCHAR(100),
    target_cluster VARCHAR(100),
    migration_status VARCHAR(50),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

INSERT INTO migration_records (
    application_name,
    source_cluster,
    target_cluster,
    migration_status
)
VALUES (
    'ClusterShift',
    'clustershift-source',
    'clustershift-target',
    'INITIALIZED'
);
