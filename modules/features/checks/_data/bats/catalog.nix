{
  safeFetch = {
    name = "safe-fetch-e2e";
    initializeGit = false;
  };
  rustCli = {
    name = "rust-cli-e2e";
    initializeGit = false;
  };
  shellWrappers = {
    name = "shell-wrapper-tests";
    initializeGit = true;
  };
}
