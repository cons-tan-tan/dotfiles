{
  owner = "deferred artifact fixture";
  buildEntries = { };
  artifacts = [
    {
      name = "deferred";
      path = throw "manual artifact path was forced";
    }
  ];
}
