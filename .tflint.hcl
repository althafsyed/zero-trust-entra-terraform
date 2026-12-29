plugin "terraform" {
  enabled = true
  preset  = "all"
}

# files are split by topic, not main/variables/outputs only
rule "terraform_standard_module_structure" {
  enabled = false
}
