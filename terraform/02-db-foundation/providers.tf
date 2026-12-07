provider "aws" {
  region  = var.region
  profile = "tf"

  default_tags {
    tags = {
      Project   = "secure-rag-lab"
      ManagedBy = "terraform"
      Lesson    = "21"
    }
  }
}
