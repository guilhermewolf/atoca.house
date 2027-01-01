resource "cloudflare_r2_bucket" "atoca_house_cluster_backup" {
  account_id    = var.account_id
  name          = "atoca-house-cluster-backup"
  jurisdiction  = "default"
  location      = "WEUR"
  storage_class = "Standard"
  lifecycle {
    prevent_destroy = true
    ignore_changes = [
      jurisdiction,
      location,
      storage_class
    ]
  }
}

resource "cloudflare_r2_bucket" "atoca_house_postgres" {
  account_id    = var.account_id
  name          = "atoca-house-postgres"
  jurisdiction  = "default"
  location      = "WEUR"
  storage_class = "Standard"
  lifecycle {
    prevent_destroy = true
    ignore_changes = [
      jurisdiction,
      location,
      storage_class
    ]
  }
}

resource "cloudflare_r2_bucket" "atoca_house_etcd" {
  account_id    = var.account_id
  name          = "atoca-house-etcd"
  jurisdiction  = "default"
  location      = "WEUR"
  storage_class = "Standard"
  lifecycle {
    prevent_destroy = true
    ignore_changes = [
      jurisdiction,
      location,
      storage_class
    ]
  }
}

# talos-backup only uploads, so retention lives here.
resource "cloudflare_r2_bucket_lifecycle" "atoca_house_etcd" {
  account_id  = var.account_id
  bucket_name = cloudflare_r2_bucket.atoca_house_etcd.name
  rules = [{
    id         = "expire-snapshots"
    enabled    = true
    conditions = { prefix = "" }
    delete_objects_transition = {
      condition = {
        type    = "Age"
        max_age = 30 * 24 * 60 * 60
      }
    }
    abort_multipart_uploads_transition = {
      condition = {
        type    = "Age"
        max_age = 7 * 24 * 60 * 60
      }
    }
  }]
}
