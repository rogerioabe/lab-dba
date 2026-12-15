provider "aws" {
  region  = "eu-north-1"
  profile = "tf"

  default_tags {
    tags = {
      Project   = "secure-rag-lab"
      ManagedBy = "terraform"
      Lesson    = "27"
    }
  }
}
