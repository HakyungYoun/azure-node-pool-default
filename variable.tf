# ---------------------------------------------------------------------------
# 추가할 노드 풀 정의
# ---------------------------------------------------------------------------
variable "node_pools" {
  description = "기존 AKS 클러스터에 추가할 노드 풀 목록"
  type = map(object({
    resource_group_name = string # 기존 AKS가 속한 리소스 그룹
    aks_cluster_name     = string # 기존 AKS 클러스터 이름
    name                = string
    vm_size             = string
    node_count          = number
    enable_auto_scaling = bool
    min_count           = optional(number)
    max_count           = optional(number)

    os_disk_size_gb = optional(number)
    os_type         = optional(string)
    mode            = optional(string) # "System" or "User"

    vnet_subnet_id = optional(string) # null이면 클러스터 기본 subnet 사용
    zones          = optional(list(string))

    node_labels = optional(map(string), {})
    node_taints = optional(list(string), [])
    tags        = optional(map(string), {})

    # AKS가 자동으로 채우는 기본값과 동일하게 명시 -> plan에서 불필요한 diff 방지
    max_surge                     = optional(string, "10%")
    drain_timeout_in_minutes      = optional(number)
    node_soak_duration_in_minutes = optional(number)

    iam = optional(map(object({
      principal_id         = string
      role_definition_name = string
    })), {})
  }))
  validation {
    condition = alltrue([
      for np in var.node_pools :
      np.enable_auto_scaling == false || (
        np.min_count != null &&
        np.max_count != null &&
        np.min_count <= np.max_count
      )
    ])
    error_message = "enable_auto_scaling=true 인 노드풀은 min_count/max_count 를 지정해야 하며 min_count <= max_count 여야 합니다."
  }
}

