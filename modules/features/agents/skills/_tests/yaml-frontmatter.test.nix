# yaml-frontmatter.nix の純関数の契約テスト。
{ lib }:
let
  fm = import ../_lib/yaml-frontmatter.nix { inherit lib; };

  withFm = "---\nname: demo\n---\nbody line\n";
  noFm = "body only\n---\nnot frontmatter\n";
in
{
  testSplitWithFrontmatter = {
    expr = fm.splitFrontmatter withFm;
    expected = {
      frontmatter = "---\nname: demo\n---\n";
      body = "body line\n";
    };
  };

  # 先頭が "---\n" でなければ全体を本文として扱う
  testSplitWithoutFrontmatter = {
    expr = fm.splitFrontmatter noFm;
    expected = {
      frontmatter = "";
      body = noFm;
    };
  };

  # 本文中の "\n---\n" (Markdown の水平線) が分割で失われないこと
  testSplitBodyKeepsHr = {
    expr = (fm.splitFrontmatter "---\na: 1\n---\npart1\n---\npart2\n").body;
    expected = "part1\n---\npart2\n";
  };

  testSplitNormalizesBomAndCrLf = {
    expr = fm.splitFrontmatter "${fm.utf8Bom}---\r\nname: demo\r\n---\r\nbody\r\n";
    expected = {
      frontmatter = "---\nname: demo\n---\n";
      body = "body\n";
    };
  };

  testSplitClosingDelimiterAtEof = {
    expr = fm.splitFrontmatter "---\nname: demo\n---";
    expected = {
      frontmatter = "---\nname: demo\n---\n";
      body = "";
    };
  };

  testEmptyFrontmatterPreservesAdjacentBodyDelimiters = {
    expr = fm.splitFrontmatter "---\n---\n---\nbody\n---";
    expected = {
      frontmatter = "---\n\n---\n";
      body = "---\nbody\n---";
    };
  };

  testLongFoldedScalarDoesNotRecursePerLine = {
    expr =
      let
        lines = [ "description: >-" ] ++ lib.replicate 12000 "  x" ++ lib.replicate 12000 "";
        field = builtins.head (fm.findFieldsInLines "description" lines);
      in
      builtins.stringLength (fm.frontmatterStringValue field);
    expected = 23999;
  };

  testSelectionAndReplacementPreserveLongBlock =
    let
      block = "description: |\n" + lib.strings.replicate 12000 "  x\n";
      original = "---\n${block}name: old\n---\nbody\n";
      selected = fm.selectFrontmatterFields [ "description" ] original;
    in
    {
      expr = {
        inherit (selected) fields filtered;
        replaced = fm.setFrontmatterField "name" "new" original;
      };
      expected = {
        fields = [
          "description"
          "name"
        ];
        filtered = "---\n${block}---\nbody\n";
        replaced = "---\n${block}name: new\n---\nbody\n";
      };
    };

  testFoldYamlBlockLines = {
    expr = fm.foldYamlBlockLines [
      "first"
      "second"
      ""
      "third"
    ];
    expected = "first second\nthird";
  };

  testFoldYamlBlockLinesPreservesMoreIndentedBreaks = {
    expr = fm.foldYamlBlockLines [
      "first"
      "  indented"
      ""
      "last"
    ];
    expected = "first\n  indented\n\nlast";
  };

  testFoldYamlBlockLinesPreservesBreakBeforeMoreIndentedLine = {
    expr = fm.foldYamlBlockLines [
      "first"
      ""
      "  indented"
    ];
    expected = "first\n\n  indented";
  };

  testFoldYamlBlockLinesTreatsTabAsContent = {
    expr = fm.foldYamlBlockLines [
      "first"
      "\t"
      "last"
    ];
    expected = "first\n\t\nlast";
  };

  testInlineCommentRequiresWhitespaceOutsideQuotes = {
    expr = map fm.stripYamlInlineComment [
      "\ttext without a comment  "
      "text#fragment\t# comment"
      "'it''s #1' # comment"
      "\"a\\\" # b\"\t# comment"
      "日本語#1 # comment"
      "# comment"
    ];
    expected = [
      "text without a comment"
      "text#fragment"
      "'it''s #1'"
      "\"a\\\" # b\""
      "日本語#1"
      ""
    ];
  };

  testSingleQuotedValueRequiresPairsOfInnerQuotes = {
    expr =
      map
        (
          inlineValue:
          fm.frontmatterStringValue {
            inherit inlineValue;
            continuation = [ ];
          }
        )
        [
          "'a''''b'"
          "'a'''b'"
          "'a'b'"
          "'it''s #1' # comment"
        ];
    expected = [
      "a''b"
      null
      null
      "it's #1"
    ];
  };

  testFoldedScalarDispatchAndStripChomp = {
    expr = fm.frontmatterStringValue (
      builtins.head (
        fm.findFrontmatterFields "description" ''
          ---
          description: >-
            First line.
            Second line.
          ---
        ''
      )
    );
    expected = "First line. Second line.";
  };

  testExplicitIndentPreservesExtraWhitespaceAndShortBlankLines = {
    expr = fm.frontmatterStringValue {
      inlineValue = "|2-";
      continuation = [
        "   first"
        " "
        "  \tlast"
      ];
    };
    expected = " first\n\n\tlast";
  };

  testInferredIndentRejectsShallowerContent = {
    expr = fm.frontmatterStringValue {
      inlineValue = ">";
      continuation = [
        "  first"
        " last"
      ];
    };
    expected = null;
  };

  testNormalizeDescriptionFoldsMultilineText = {
    expr = fm.normalizeDescription ''
      Slack automation CLI for AI agents.

        Use when Slack interaction is required.
    '';
    expected = "Slack automation CLI for AI agents. Use when Slack interaction is required.";
  };

  testNormalizeDescriptionTrimsLongMixedPadding = {
    expr =
      let
        padding = lib.strings.replicate 6000 " \t";
      in
      fm.normalizeDescription "${padding}あ🙂 text あ${padding}";
    expected = "あ🙂 text あ";
  };

  testTrimWhitespacePreservesStoreContext =
    let
      path = builtins.toFile "description" "";
    in
    {
      expr = builtins.getContext (fm.trimWhitespace "\t${path} ");
      expected = builtins.getContext path;
    };

  testSetFrontmatterFieldWithFrontmatter = {
    expr = fm.setFrontmatterField "disable-model-invocation" "true" withFm;
    expected = "---\ndisable-model-invocation: true\nname: demo\n---\nbody line\n";
  };

  testSetFrontmatterFieldWithoutFrontmatter = {
    expr = fm.setFrontmatterField "disable-model-invocation" "true" noFm;
    expected = "---\ndisable-model-invocation: true\n---\n${noFm}";
  };

  testSetFrontmatterFieldReplacesExisting = {
    expr = fm.setFrontmatterField "disable-model-invocation" "true" ''
      ---
      name: demo
      disable-model-invocation: false
      ---
      body
    '';
    expected = ''
      ---
      name: demo
      disable-model-invocation: true
      ---
      body
    '';
  };

  testSetFrontmatterFieldReplacesBlockValue = {
    expr = fm.setFrontmatterField "description" "New description." ''
      ---
      name: demo
      description: |
        Old description.
        More old text.
      license: MIT
      ---
      body
    '';
    expected = ''
      ---
      name: demo
      description: New description.
      license: MIT
      ---
      body
    '';
  };

  testFilterFrontmatterFields = {
    expr =
      fm.filterFrontmatterFields
        [
          "name"
          "description"
          "license"
          "compatibility"
          "metadata"
          "hidden"
        ]
        ''
          ---
          name: demo
          description: |
            Multi-line description.
          license: MIT
          compatibility: Requires git and network access
          metadata:
            author: Example
          allowed-tools: Bash(example:*)
          hooks:
            PreToolUse: echo unsafe
          hidden: true
          ---
          body
        '';
    expected = ''
      ---
      name: demo
      description: |
        Multi-line description.
      license: MIT
      compatibility: Requires git and network access
      metadata:
        author: Example
      hidden: true
      ---
      body
    '';
  };

  testFilterFrontmatterFieldsAllowsExplicitField = {
    expr =
      fm.filterFrontmatterFields
        [
          "name"
          "description"
          "allowed-tools"
        ]
        ''
          ---
          name: demo
          description: Demo.
          allowed-tools: Bash(example:*)
          hidden: true
          ---
          body
        '';
    expected = ''
      ---
      name: demo
      description: Demo.
      allowed-tools: Bash(example:*)
      ---
      body
    '';
  };

  testFrontmatterFieldNamesListsTopLevelFields = {
    expr = fm.frontmatterFieldNames ''
      ---
      name: demo
      description: |
        Demo skill.
      metadata:
        author: Example
      allowed-tools: Bash(example:*)
      # comment
      hidden: true
      ---
      body
    '';
    expected = [
      "name"
      "description"
      "metadata"
      "allowed-tools"
      "hidden"
    ];
  };

  testFrontmatterFieldNamesAllowsLeadingWhitespaceAndComments = {
    expr = fm.frontmatterFieldNames "---\n  \n  # comment\nname: demo\ndescription: Demo.\n---\nbody\n";
    expected = [
      "name"
      "description"
    ];
  };

  # YAML merge key など、許可fieldの継続行ではない構文は保持しない。
  testFilterFrontmatterFieldsDropsUnknownTopLevelSyntax = {
    expr = fm.filterFrontmatterFields [ "name" "description" ] ''
      ---
      name: demo
      description: Demo.
      <<: *defaults
        allowed-tools: Bash(example:*)
      ---
      body
    '';
    expected = ''
      ---
      name: demo
      description: Demo.
      ---
      body
    '';
  };

  testFilterFrontmatterFieldsWithoutFrontmatter = {
    expr = fm.filterFrontmatterFields [ "name" "description" ] noFm;
    expected = noFm;
  };

  testFilterFrontmatterFieldsBlocksAllowedToolsWithCrLf = {
    expr = fm.filterFrontmatterFields [
      "name"
      "description"
    ] "---\r\nname: demo\r\ndescription: Demo.\r\nallowed-tools: Bash(example:*)\r\n---\r\nbody\r\n";
    expected = "---\nname: demo\ndescription: Demo.\n---\nbody\n";
  };

  testFilterFrontmatterFieldsBlocksAllowedToolsWithBom = {
    expr = fm.filterFrontmatterFields [
      "name"
      "description"
    ] "${fm.utf8Bom}---\nname: demo\ndescription: Demo.\nallowed-tools: Bash(example:*)\n---\nbody\n";
    expected = "---\nname: demo\ndescription: Demo.\n---\nbody\n";
  };

  testUtf8CodePointLength = {
    expr = fm.utf8CodePointLength "aあ🙂";
    expected = 3;
  };

}
