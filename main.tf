# ---------------------------------------------------------------------------
# 기존 AKS 클러스터에 노드 풀 추가
# 클러스터 자체는 data source로 참조만 하고, 새로 생성/추적되는 리소스는
# azurerm_kubernetes_cluster_node_pool 뿐이다.
# ---------------------------------------------------------------------------
resource "azurerm_kubernetes_cluster_node_pool" "node_pool" {
  for_each = var.node_pools

  name = each.value.name

  kubernetes_cluster_id = data.azurerm_kubernetes_cluster.aks[
    "${each.value.resource_group_name}|${each.value.aks_cluster_name}"
  ].id

  vm_size = each.value.vm_size
  mode    = each.value.mode

  # ---------------------------------------------------------------------
  # Auto scaling 사용 여부에 따라 아래 두 블록 중 하나만 적용됨
  # (tfvars의 enable_auto_scaling 값으로 자동 분기, 코드 수정 불필요)
  #
  # - enable_auto_scaling = false 인 경우
  #   -> node_count 값 사용, min_count/max_count는 null
  # - enable_auto_scaling = true 인 경우
  #   -> node_count는 null (Azure가 자동 조정하므로 고정값을 주면 안 됨)
  #   -> min_count/max_count 필수로 채워줘야 함 (tfvars에서 지정)
  # ---------------------------------------------------------------------
  node_count           = each.value.enable_auto_scaling ? null : each.value.node_count
  auto_scaling_enabled = each.value.enable_auto_scaling
  min_count            = each.value.enable_auto_scaling ? each.value.min_count : null
  max_count            = each.value.enable_auto_scaling ? each.value.max_count : null

  os_disk_size_gb = each.value.os_disk_size_gb
  os_type         = each.value.os_type

  vnet_subnet_id = each.value.vnet_subnet_id
  zones          = each.value.zones

  node_labels = each.value.node_labels
  node_taints = each.value.node_taints
  tags        = each.value.tags

  upgrade_settings {
    max_surge = each.value.max_surge
    drain_timeout_in_minutes = each.value.drain_timeout_in_minutes
    node_soak_duration_in_minutes = each.value.node_soak_duration_in_minutes
  }
}

# ---------------------------------------------------------------------------
# 노드 풀 단위 IAM (Role Assignment)
# var.node_pools 의 각 풀에 정의된 iam 맵(중첩 구조)을 flatten 해서
# "풀이름|iam키" 형태의 단일 맵으로 만든 뒤 for_each 로 생성한다.
#
# scope 는 해당 노드 풀(agent pool) 리소스 자체.
# ※ role assignment 를 생성하려면 apply 를 수행하는 주체(SP)에게
#   대상 scope 에 대한 Microsoft.Authorization/roleAssignments/write 권한
#   (Owner / User Access Administrator / RBAC Administrator 등)이 필요하다.
# ---------------------------------------------------------------------------
locals {
  node_pool_role_assignments = merge([
    for pool_key, pool in var.node_pools : {
      for iam_key, iam in pool.iam :
      "${pool_key}|${iam_key}" => {
        pool_key             = pool_key
        principal_id         = iam.principal_id
        role_definition_name = iam.role_definition_name
      }
    }
  ]...)
}

resource "azurerm_role_assignment" "node_pool" {
  for_each = local.node_pool_role_assignments

  scope                = azurerm_kubernetes_cluster_node_pool.node_pool[each.value.pool_key].id
  principal_id         = each.value.principal_id
  role_definition_name = each.value.role_definition_name
}

