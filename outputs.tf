output "cluster_name" {
  description = "Name of the EKS cluster."
  value       = aws_eks_cluster.main.name
}

output "cluster_endpoint" {
  description = "Kubernetes API endpoint. Private by default, so this resolves inside the VPC."
  value       = aws_eks_cluster.main.endpoint
}

output "cluster_oidc_issuer_url" {
  description = "OIDC issuer URL for the cluster, used when wiring up IRSA roles for workloads."
  value       = aws_eks_cluster.main.identity[0].oidc[0].issuer
}

output "oidc_provider_arn" {
  description = "ARN of the IAM OIDC provider. Workload IRSA trust policies reference this."
  value       = aws_iam_openid_connect_provider.cluster.arn
}

output "vpc_id" {
  description = "ID of the platform VPC."
  value       = aws_vpc.main.id
}

output "private_subnet_ids" {
  description = "Private subnet IDs, where nodes and internal load balancers live."
  value       = aws_subnet.private[*].id
}

output "public_subnet_ids" {
  description = "Public subnet IDs, for internet-facing load balancers and NAT gateways."
  value       = aws_subnet.public[*].id
}

output "node_group_name" {
  description = "Name of the managed node group."
  value       = aws_eks_node_group.main.node_group_name
}

output "kubeconfig_command" {
  description = "Command that writes a kubeconfig entry for this cluster. Run it from somewhere that can reach the private endpoint."
  value       = "aws eks update-kubeconfig --region ${var.aws_region} --name ${aws_eks_cluster.main.name}"
}

output "cluster_access_entry_principals" {
  description = "IAM principal ARNs granted Kubernetes access through access entries, by entry name. Empty means only the cluster creator has access."
  value       = { for name, entry in aws_eks_access_entry.this : name => entry.principal_arn }
}
