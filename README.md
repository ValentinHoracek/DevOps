# DevOps

## Tools

[![Terraform](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FValentinHoracek%2FDevOps%2Fmain%2Fversions.json&query=%24.terraform.version&label=Terraform&color=623CE4&logo=terraform)](https://www.terraform.io/)
[![TFLint](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FValentinHoracek%2FDevOps%2Fmain%2Fversions.json&query=%24.tflint.version&label=TFLint&color=4F5D95&logo=terraform&logoColor=white)](https://github.com/terraform-linters/tflint)
[![Checkov](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FValentinHoracek%2FDevOps%2Fmain%2Fversions.json&query=%24.checkov.version&label=Checkov&color=0C0C0C)](https://www.checkov.io/)
[![actionlint](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2FValentinHoracek%2FDevOps%2Fmain%2Fversions.json&query=%24.actionlint.version&label=actionlint&color=2088FF&logo=githubactions&logoColor=white)](https://github.com/rhysd/actionlint)

The badges read [`versions.json`](versions.json), the single source of tool versions: the workflows use the same file, so a badge always shows the version the pipeline really runs. Renovate updates it by pull request. Terraform provider versions are in [`Terraform/.terraform.lock.hcl`](Terraform/.terraform.lock.hcl) (updated by Dependabot).

## Automatic actions
### Terraform Quality Checks
Check Terraform with
- TFLint
- Checkov

## Setup
Run actions from GitHub.
- Terraform Apply
  - Creating new Linode server
  - Creating DNS records in CloudFlare (Jenkins)
- Terraform Destroy
  - Deleting created Linode server
  - Removing DNS record in CLoudFlare (Jenkins)
 
## Local

Run commands from local pc.

`terraform init` Initialize working directory.

`terraform plan` Preview changes.

`terraform apply` Apply changes - create new resources.

`terraform destroy` Remove changes - destroy new resources.

Update code if Terraform Quality Check fails.

`terraform fmt` Format terraform code.
