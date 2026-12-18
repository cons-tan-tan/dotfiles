{
  safeFetch.name = "safe-fetch-e2e";
  rustCli.name = "rust-cli-e2e";
  shellWrappers = {
    name = "shell-wrapper-tests";
    initializeGit = true;
  };
}
