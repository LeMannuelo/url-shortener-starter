terraform {
  required_version = ">= 1.11" # 1.11+: atributos "write-only" (secretos que no quedan en el state)

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.12"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.9"
    }
    time = {
      source  = "hashicorp/time"
      version = "~> 0.13"
    }
  }

  # El state vive en el bucket creado a mano (paso manual 2 del enunciado).
  # Un bloque backend no admite variables: los valores van escritos aquí.
  backend "gcs" {
    bucket = "url-shortener-516820-tfstate"
    prefix = "terraform/state"
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}
