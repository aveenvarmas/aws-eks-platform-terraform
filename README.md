# AWS EKS platform with Terraform

A portfolio / reference implementation of the EKS platform layer I would
start a team on: a VPC with nodes in private subnets, a private API
endpoint, IRSA wired up from day one, managed addons, secrets encrypted
with a customer-managed KMS key, and control plane plus flow logs with a
retention limit set before they start growing.

It is deliberately one flat root module built from plain AWS resources,
not a wrapper around a community module. The community EKS module is good,
but when something breaks at 2am I want to read the actual resources, not
three layers of module variables. Split this into modules when a second
team needs to reuse pieces independently, not before.

## Architecture

```mermaid
flowchart TB
    subgraph vpc["VPC 10.30.0.0/16"]
        subgraph public["Public subnets (3 AZs)"]
            nat["NAT gateway<br/>single by default, one per AZ for prod"]
            elb["internet-facing load balancers"]
        end
        subgraph private["Private subnets (3 AZs)"]
            nodes["Managed node group<br/>ON_DEMAND, one node at a time on update"]
            ilb["internal load balancers"]
        end
        api["EKS control plane<br/>private endpoint<br/>all five log types on"]
    end
    kms["KMS key<br/>secrets encryption, rotation on"]
    oidc["IAM OIDC provider<br/>IRSA for workloads"]
    csi["EBS CSI addon<br/>own IAM role, scoped to its service account"]
    logs["CloudWatch Logs<br/>control plane + VPC flow logs, 30 days"]
    nodes --> nat
    api --> nodes
    api --> kms
    api --> oidc
    oidc --> csi
    api --> logs
```

## What is in here

| File | Purpose |
| --- | --- |
| `network.tf` | VPC, public/private subnets across 3 AZs with load balancer discovery tags, NAT, route tables, restricted default security group, VPC flow logs |
| `cluster.tf` | EKS cluster (private endpoint, KMS secrets encryption, all control plane log types), managed node group, vpc-cni / kube-proxy / coredns / EBS CSI managed addons |
| `iam.tf` | Cluster role, node role, OIDC provider for IRSA, and the EBS CSI driver's own role scoped to its service account |
| `access.tf` | EKS access entries and policy associations: who can administer the cluster, granted per IAM principal instead of through the aws-auth ConfigMap |
| `variables.tf` | Typed, validated inputs with sane dev defaults |
| `outputs.tf` | Cluster name and endpoint, OIDC issuer and provider ARN, subnet IDs, and the kubeconfig command |
| `versions.tf` | Pinned Terraform and provider versions |
| `environments/dev.tfvars.example` | Example inputs. Copy it, never commit the real file |
| `.github/workflows/terraform.yml` | `fmt -check`, `validate`, tflint on every push and PR |

## Design decisions

- **Private API endpoint by default.** `kubectl` runs from inside the VPC:
  VPN, a bastion, or a CI runner in the VPC. Public access is available
  but requires an explicit CIDR allowlist; a precondition rejects the
  unrestricted version, because that is the setting that ends up in
  incident reports.
- **Nodes only in private subnets.** Public subnets exist for NAT and
  internet-facing load balancers, and even they do not auto-assign public
  IPs. Subnets carry the `kubernetes.io/role/elb` and
  `kubernetes.io/role/internal-elb` tags so load balancer provisioning
  finds them without extra configuration.
- **IRSA, not a fat node role.** The node role has the three managed
  policies nodes need and nothing else. Anything that needs AWS access,
  starting with the EBS CSI driver, gets its own role whose trust policy
  names the exact namespace and service account. Widening the node role
  gives every pod on the node those permissions, which is how a small
  compromise becomes a big one.
- **Access entries, not aws-auth.** Who can administer the cluster is
  declared in `cluster_access_entries` and granted through EKS access
  entries with access policies, so grants are visible in the AWS API
  and CloudTrail instead of living in a ConfigMap inside the cluster.
  Nothing is granted by default beyond the cluster creator, whose admin
  bootstrap is stated explicitly in `cluster.tf`. Each entry defaults
  to the view-only policy, so a forgotten `policy_arn` grants read
  access rather than admin, and validation keeps
  `AmazonEKSClusterAdminPolicy` at cluster scope while team access can
  be scoped down to named namespaces.
- **Managed addons.** vpc-cni, kube-proxy, coredns and the EBS CSI driver
  are EKS managed addons, so their versions move with the cluster upgrade
  instead of being forgotten until they block one.
- **Logs with a ceiling.** The control plane log group is created here,
  with retention, instead of letting EKS create it with no expiry. All
  five log types are on; audit logs are the ones you want after the fact,
  and you cannot turn them on retroactively. VPC flow logs go to
  CloudWatch the same way.
- **The autoscaler owns desired size.** Terraform sets the starting node
  count and then ignores it via `ignore_changes`. Without that, every
  apply quietly resets whatever the autoscaler decided.
- **One NAT gateway by default.** It is the single biggest fixed cost in
  a small EKS VPC after the nodes themselves. Fine for dev, a real
  availability trade-off for prod, so it is a variable with the reasoning
  written next to it rather than a hidden default.

## Security notes

- Kubernetes secrets are encrypted with a customer-managed KMS key with
  rotation on, not the AWS-managed default.
- The public API endpoint cannot be opened to the world: a precondition
  rejects `0.0.0.0/0` in the allowlist, on top of requiring the
  allowlist to exist at all.
- The VPC default security group has its rules stripped. Nothing uses
  it, and a permissive group lying around gets attached by mistake
  eventually.
- No credentials, keys or tokens anywhere in this repo. Authentication
  is the AWS provider's normal chain locally, and in CI nothing here
  needs AWS access at all: the workflow only formats, validates and
  lints. A plan/apply pipeline should assume an IAM role through GitHub
  OIDC rather than store access keys as secrets.

## Cost notes

The fixed costs are the EKS control plane, the NAT gateway (one by
default, three if you turn `single_nat_gateway` off), and the nodes.
CloudWatch log ingestion for control plane and flow logs is real but
small at this size, and the 30-day retention keeps storage bounded.
There are no interface VPC endpoints here; if nodes need to reach AWS
APIs without NAT, that is the next thing to add, priced per endpoint
per AZ.

## Running it

You need an AWS account and credentials the provider can find (AWS CLI
profile, environment, or an assumed role). Nothing here creates access
keys.

```bash
cp environments/dev.tfvars.example dev.tfvars
terraform init
terraform plan -var-file=dev.tfvars
terraform apply -var-file=dev.tfvars

# From somewhere that can reach the private endpoint:
aws eks update-kubeconfig --region us-east-1 --name eks-platform-dev
kubectl get nodes
```

Before using this for anything shared, configure a remote backend with
locking and uncomment the backend block in `versions.tf`:

```hcl
backend "s3" {
  bucket       = "your-terraform-state-bucket"
  key          = "eks-platform/dev/terraform.tfstate"
  region       = "us-east-1"
  encrypt      = true
  use_lockfile = true
}
```

Pin `kubernetes_version` in your tfvars once the cluster exists, so
control plane upgrades are a reviewed change with the addon versions
following, not something that happens because a default moved.

## What is deliberately not in here

Ingress, autoscaling beyond the node group's own bounds, and workload
deployment. Those belong to the platform layer above this one; this repo
stops at a cluster that is safe to hand over. Destroying is
`terraform destroy -var-file=dev.tfvars`, and note the KMS key waits out
its 30-day deletion window, which is intentional.
