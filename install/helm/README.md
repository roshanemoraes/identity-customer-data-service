# Customer Data Service Helm Chart

This chart deploys the Customer Data Service (CDS) on Kubernetes.

## Layout

| Path | What it holds |
|---|---|
| `Chart.yaml` | The chart name and version |
| `values.yaml` | The settings of the deployment, under `cloud.deployment.cds`, `cloud.service` and `cloud.ingress` |
| `conf/deployment.yaml` | The CDS `deployment.yaml`, rendered from the values and mounted at `/app/repository/conf/deployment.yaml` |
| `templates/cds-deployment.yaml` | The CDS deployment |
| `templates/config-map.yaml` | The ConfigMap that holds the rendered `deployment.yaml` |
| `templates/secret.yaml` | The secret that passes `cloud.deployment.cds.secrets` to CDS as environment variables |
| `templates/service.yaml` | The service in front of the CDS pods, with the public port and the sync port |
| `templates/ingress.yaml` | The ingress of the health and readiness endpoints, and of the organization APIs (`/t/<org>/cds/api/v1/`) |
| `templates/hpa.yaml` | The horizontal pod autoscaler |
| `templates/pdb.yaml` | The pod disruption budget, when there is more than one replica |

## Prerequisites

- The CDS image. The chart pulls `wso2/customer-data-directory` with the appVersion of the chart as
  its tag. To pull another, set `cloud.deployment.cds.dockerRegistry`, `imageName`, and `digest` or `tag`.
  The chart pulls the image by digest when it is set, and by tag otherwise.
- A PostgreSQL database, with the tables of `dbscripts/postgres.sql` created. More than one replica needs
  PostgreSQL, as SQLite is not shared storage.
- A secret named `customer-data-service-keys` in the release namespace, with the TLS files that
  `cloud.deployment.cds.tls` names: `server_cert`, `server_key` and `trust_store`, and `client_trust_store`
  when `cloud.deployment.cds.config.sync.requireClientCert` is true.
- The NGINX ingress controller, and a TLS secret for the ingress host, named `cds-tls` or as
  `cloud.ingress.tlsSecretName` sets. Set `cloud.ingress.enabled` to false to expose CDS another way.

## Install

```bash
helm install cds ./install/helm --namespace cds --create-namespace \
  --set cloud.deployment.cds.config.datasource.hostname=<postgres-host> \
  --set cloud.deployment.cds.config.identityServer.host=<identity-server-host> \
  --set cloud.ingress.hostName=<cds-host>
```

Set the credentials under `cloud.deployment.cds.secrets` from a values file that is kept out of version
control, rather than with `--set`.

`cloud.deployment.cds.config.serverUrl`, the public URL of CDS, defaults to `https://<cloud.ingress.hostName>`.

Two settings are off by default:

- `cloud.deployment.cds.config.identityServer.isSystemAppGrantEnabled`, which fetches tokens with the system
  application grant, from the host `ADUISHostname` sets. A standard Identity Server does not support the grant.
- `cloud.ingress.ratelimit.enabled`, a rate limit set with an NGINX `configuration-snippet` annotation. The
  ingress-nginx controller rejects snippet annotations unless `allow-snippet-annotations` is on. From
  ingress-nginx 1.12, the controller also rejects them unless `annotations-risk-level` is `Critical`, as
  `configuration-snippet` is a Critical annotation and the default level is `High`. The
  annotation uses the `limit_req` zone that `cloud.ingress.ratelimit.cds.zoneName` names, `customerDataService`
  by default, and the chart does not create it. Define it in the controller's `http-snippet`, with the size
  and rate for your deployment, for example `limit_req_zone $binary_remote_addr zone=customerDataService:10m rate=250r/s;`.

The chart sets no AppArmor profile. When every node runs AppArmor, set `cloud.deployment.cds.appArmorProfile`
to `RuntimeDefault`. A node without AppArmor rejects such a pod, and the deployment keeps creating new ones.

## Sync port

The endpoints only the Identity Server calls (`.../sync` and `.../organizations/event-sync`) are served on
`cloud.deployment.cds.syncPort` (8901), not on the public port. The service exposes the sync port as
`sync-https`, and the ingress does not route to it. Point the Identity Server at it from inside the
cluster:

```toml
[customer_data_service]
sync_url = "https://cds-service.<namespace>.svc:8901"
```

## Check the chart

```bash
helm lint install/helm
helm template cds install/helm
```
