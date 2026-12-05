provider "aws" {
  region  = var.region
  profile = "tf"

  default_tags {
    tags = {
      Project   = "lab-dba"
      ManagedBy = "terraform"
      Lesson    = "20"
    }
  }
}
