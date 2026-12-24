# Who can talk to the Kubernetes API, granted through EKS access entries
# instead of the aws-auth ConfigMap. Access entries are IAM-native: the
# grant is visible in the AWS API, shows up in CloudTrail, and removing
# it does not mean editing a ConfigMap inside the cluster you may have
# just locked yourself out of.
#
# Nothing is granted by default. The identity that creates the cluster
# keeps admin through bootstrap_cluster_creator_admin_permissions (see
# cluster.tf); everyone else is added explicitly through
# cluster_access_entries, one IAM principal at a time, each paired with
# a single EKS access policy scoped to the cluster or to namespaces.

resource "aws_eks_access_entry" "this" {
  for_each = var.cluster_access_entries

  cluster_name      = aws_eks_cluster.main.name
  principal_arn     = each.value.principal_arn
  kubernetes_groups = each.value.kubernetes_groups
  type              = "STANDARD"
}

# The policy association is what actually authorizes the principal.
# An entry on its own authenticates; without a policy (or Kubernetes
# groups with RBAC bindings behind them) it can do nothing.
resource "aws_eks_access_policy_association" "this" {
  for_each = var.cluster_access_entries

  cluster_name  = aws_eks_cluster.main.name
  principal_arn = aws_eks_access_entry.this[each.key].principal_arn
  policy_arn    = each.value.policy_arn

  access_scope {
    type       = each.value.access_scope.type
    namespaces = each.value.access_scope.namespaces
  }
}
