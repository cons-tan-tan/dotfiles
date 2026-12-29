# SKILL.md 等の YAML frontmatter に対する汎用テキスト処理。
# skill 固有の判断 (どのフィールドを許すか等) は skill-policy.nix に置く。
{ lib }:
let
  # Consume the result in order so each line can reuse the previous decision.
  scanLines =
    step: initial: lines:
    let
      scanned = lib.imap0 (
        index: line: step (if index == 0 then initial else builtins.elemAt scanned (index - 1)) line
      ) lines;
    in
    scanned;
in
rec {
  utf8Bom = builtins.fromJSON ''"\uFEFF"'';

  utf8ContinuationBytes = map (
    value: builtins.substring 1 1 (builtins.fromJSON ''"\u00${lib.toHexString value}"'')
  ) (lib.range 128 191);

  utf8CodePointLength =
    text:
    builtins.stringLength (
      builtins.replaceStrings utf8ContinuationBytes (map (_: "") utf8ContinuationBytes) text
    );

  trimWhitespace = line: lib.addContextFrom line (lib.trim line);

  normalizeDescription =
    text:
    lib.concatStringsSep " " (
      lib.filter (line: line != "") (
        map trimWhitespace (
          lib.splitString "\n" (builtins.replaceStrings [ "\r\n" "\r" ] [ "\n" "\n" ] text)
        )
      )
    );

  isYamlBlockEmptyLine = line: builtins.match "^ *$" line != null;

  # 引用符の外で、行頭か空白の直後にある # からコメントが始まる。
  # 構文の判定には ASCII だけを使い、UTF-8 の値は元の文字列から切り出す。
  stripYamlInlineComment =
    text:
    let
      normalized = trimWhitespace text;
      length = builtins.stringLength normalized;
      first = builtins.substring 0 1 normalized;
      quote = if first == "'" || first == "\"" then first else null;
      scan =
        index: quoted: escaped:
        if index >= length then
          normalized
        else
          let
            character = builtins.substring index 1 normalized;
            nextCharacter = builtins.substring (index + 1) 1 normalized;
            previousIsWhitespace =
              index == 0
              || builtins.elem (builtins.substring (index - 1) 1 normalized) [
                " "
                "\t"
              ];
          in
          if !quoted && character == "#" && previousIsWhitespace then
            trimWhitespace (builtins.substring 0 index normalized)
          else if quoted && quote == "'" && character == "'" && nextCharacter == "'" then
            scan (index + 2) true false
          else if character == quote && !escaped then
            scan (index + 1) (!quoted) false
          else
            scan (index + 1) quoted (quoted && quote == "\"" && character == "\\" && !escaped);
    in
    if lib.hasInfix "#" normalized then scan 0 false false else normalized;

  takeWhile =
    predicate: values:
    let
      length = lib.lists.findFirstIndex (value: !predicate value) (builtins.length values) values;
    in
    lib.take length values;

  splitTrailingBlankLines =
    lines:
    let
      trailingBlankCount = lib.foldl' (
        count: line: if isYamlBlockEmptyLine line then count + 1 else 0
      ) 0 lines;
    in
    {
      inherit trailingBlankCount;
      core = lib.take (builtins.length lines - trailingBlankCount) lines;
    };

  foldYamlBlockLines =
    lines:
    let
      isEmpty = isYamlBlockEmptyLine;
      isMoreIndented = line: !isEmpty line && (lib.hasPrefix " " line || lib.hasPrefix "\t" line);
      length = builtins.length lines;
      appendSeparator =
        index: current:
        let
          next = builtins.elemAt lines (index + 1);
          nextNonEmpty =
            if isEmpty next then
              lib.findFirst (line: !isEmpty line) null (lib.drop (index + 2) lines)
            else
              next;
          separator =
            if index + 1 == length then
              ""
            else if
              isEmpty current || isMoreIndented current || (nextNonEmpty != null && isMoreIndented nextNonEmpty)
            then
              "\n"
            else if isEmpty next then
              ""
            else
              " ";
        in
        current + separator;
    in
    lib.concatStrings (lib.imap0 appendSeparator lines);

  normalizeText =
    text:
    lib.removePrefix utf8Bom (
      builtins.replaceStrings
        [
          "\r\n"
          "\r"
        ]
        [
          "\n"
          "\n"
        ]
        text
    );

  # SKILL.md を YAML frontmatter と本文に分ける。frontmatter が無い場合は
  # 全体を本文として扱う。
  parseFrontmatter =
    text:
    let
      normalized = normalizeText text;
      # The extra newline also matches a closing delimiter at EOF.
      padded = normalized + "\n";
      delimiter = "\n---\n";
      sections = lib.splitString delimiter (lib.removePrefix "---" padded);
      content = lib.removePrefix "\n" (builtins.head sections);
      rest = builtins.tail sections;
    in
    if !lib.hasPrefix "---\n" padded then
      {
        frontmatter = "";
        body = normalized;
        lines = [ ];
      }
    else if rest == [ ] then
      throw "unterminated skill frontmatter"
    else
      {
        lines = lib.splitString "\n" content;
        frontmatter = renderFrontmatter content;
        body = lib.removeSuffix "\n" (lib.concatStringsSep delimiter rest);
      };

  renderFrontmatter = content: "---\n${content}\n---\n";

  splitFrontmatter = text: removeAttrs (parseFrontmatter text) [ "lines" ];

  setFrontmatterField =
    key: value: original:
    let
      parsed = parseFrontmatter original;
      fieldLine = "${key}: ${value}";
      hasField = line: lib.hasPrefix "${key}:" line;
      update =
        previous: line:
        let
          skip = previous.skipContinuation && isContinuation line;
          replace = hasField line;
        in
        {
          skipContinuation = skip || replace;
          output = lib.optional (!skip) (if replace then fieldLine else line);
        };
      updated =
        if lib.any hasField parsed.lines then
          lib.concatMap (entry: entry.output) (scanLines update { skipContinuation = false; } parsed.lines)
        else
          [ fieldLine ] ++ parsed.lines;
    in
    renderFrontmatter (lib.concatStringsSep "\n" updated) + parsed.body;

  isContinuation = line: line == "" || lib.hasPrefix " " line || lib.hasPrefix "\t" line;

  fieldNamePattern = "[A-Za-z0-9_-]+";
  isFrontmatterFieldName = name: builtins.match "^${fieldNamePattern}$" name != null;
  fieldName =
    line:
    let
      match = builtins.match "^(${fieldNamePattern}):.*$" line;
    in
    if match == null then null else builtins.head match;

  # top-level frontmatter のうち許可した field とその継続行だけを残す。
  # 未知の YAML 構文を field の継続として扱わないことで fail closed にする。
  selectFrontmatterFields =
    allowedFields: original:
    let
      source = parseFrontmatter original;
      scan =
        previous: line:
        let
          name = fieldName line;
          trimmed = trimWhitespace line;
        in
        {
          inherit line name;
          seenField = name != null || previous.seenField;
          supported =
            name != null
            || (previous.seenField && isContinuation line)
            || trimmed == ""
            || lib.hasPrefix "#" trimmed;
          keep =
            if name != null then
              builtins.elem name allowedFields
            else
              previous.keep && (isContinuation line || lib.hasPrefix "#" line);
        };
      scanned = scanLines scan {
        keep = false;
        seenField = false;
      } source.lines;
      invalidLines = lib.concatMap (entry: lib.optional (!entry.supported) entry.line) scanned;
      names = lib.concatMap (entry: lib.optional (entry.name != null) entry.name) scanned;
      keptLines = lib.concatMap (entry: lib.optional entry.keep entry.line) scanned;
    in
    {
      inherit (source) frontmatter;
      fields =
        assert lib.assertMsg (invalidLines == [ ])
          "skill frontmatter contains unsupported top-level syntax: ${lib.concatStringsSep ", " invalidLines}";
        lib.unique names;
      filtered =
        if source.frontmatter == "" then
          original
        else
          renderFrontmatter (lib.concatStringsSep "\n" keptLines) + source.body;
    };

  filterFrontmatterFields =
    allowedFields: original: (selectFrontmatterFields allowedFields original).filtered;
  frontmatterFieldNames = original: (selectFrontmatterFields [ ] original).fields;

  findFieldsInLines =
    key: lines:
    lib.concatLists (
      lib.imap0 (
        index: line:
        let
          match = builtins.match "^${key}:[ ]*(.*)$" line;
        in
        lib.optional (match != null) {
          inlineValue = builtins.head match;
          continuation = takeWhile isContinuation (lib.drop (index + 1) lines);
        }
      ) lines
    );

  findFrontmatterFields = key: text: findFieldsInLines key (parseFrontmatter text).lines;

  frontmatterStringValue =
    field:
    let
      inlineValue = stripYamlInlineComment field.inlineValue;
      isBlockScalar = builtins.match "^[|>]([+-]?[1-9]?|[1-9][+-]?)$" inlineValue != null;
      explicitIndent = lib.findFirst (character: builtins.match "^[1-9]$" character != null) null (
        lib.stringToCharacters inlineValue
      );
      firstContentLine = lib.findFirst (line: !isYamlBlockEmptyLine line) null field.continuation;
      indent =
        if explicitIndent != null then
          lib.strings.replicate (builtins.fromJSON explicitIndent) " "
        else if firstContentLine != null then
          builtins.head (builtins.match "( *).*" firstContentLine)
        else
          "";
      hasValidBlockIndent =
        indent != ""
        && lib.all (line: isYamlBlockEmptyLine line || lib.hasPrefix indent line) field.continuation;
      decodedBlockLines = map (builtins.substring (builtins.stringLength indent) (-1)) field.continuation;
      blockHasValue = lib.any (line: trimWhitespace line != "") decodedBlockLines;
      keepTrailingLines = lib.hasInfix "+" inlineValue;
      stripTrailingLines = lib.hasInfix "-" inlineValue;
      splitBlockLines = splitTrailingBlankLines decodedBlockLines;
      blockContent =
        if lib.hasPrefix ">" inlineValue then
          foldYamlBlockLines splitBlockLines.core
        else
          lib.concatStringsSep "\n" splitBlockLines.core;
      trailingNewlineCount =
        if stripTrailingLines then
          0
        else if keepTrailingLines then
          1 + splitBlockLines.trailingBlankCount
        else
          1;
      blockValue = blockContent + lib.strings.replicate trailingNewlineCount "\n";
      isDoubleQuoted =
        builtins.stringLength inlineValue >= 2
        && lib.hasPrefix "\"" inlineValue
        && lib.hasSuffix "\"" inlineValue;
      jsonValue =
        if isDoubleQuoted then
          builtins.tryEval (builtins.fromJSON inlineValue)
        else
          {
            success = false;
            value = null;
          };
      isSingleQuoted =
        builtins.stringLength inlineValue >= 2
        && lib.hasPrefix "'" inlineValue
        && lib.hasSuffix "'" inlineValue;
      singleQuotedInner = lib.removeSuffix "'" (lib.removePrefix "'" inlineValue);
      hasValidSingleQuotePairs =
        !lib.hasInfix "'" (builtins.replaceStrings [ "''" ] [ "" ] singleQuotedInner);
      singleQuotedValue = builtins.replaceStrings [ "''" ] [ "'" ] singleQuotedInner;
      lowerValue = lib.toLower inlineValue;
      isNonStringPlainScalar =
        builtins.elem lowerValue [
          "null"
          "~"
          "true"
          "false"
          "yes"
          "no"
          "on"
          "off"
          ".nan"
          ".inf"
          "+.inf"
          "-.inf"
        ]
        || builtins.match "^[-+]?[0-9]+([.][0-9]+)?$" inlineValue != null
        || lib.any (prefix: lib.hasPrefix prefix inlineValue) [
          "["
          "{"
          "!"
          "&"
          "*"
          "|"
          ">"
          "'"
          "\""
        ];
    in
    if isBlockScalar then
      if hasValidBlockIndent && blockHasValue then blockValue else null
    else if isDoubleQuoted then
      if jsonValue.success && builtins.isString jsonValue.value && jsonValue.value != "" then
        jsonValue.value
      else
        null
    else if isSingleQuoted then
      if hasValidSingleQuotePairs && singleQuotedValue != "" then singleQuotedValue else null
    else if inlineValue == "" || lib.hasPrefix "#" inlineValue || isNonStringPlainScalar then
      null
    else
      inlineValue;

  ensureTrailingNewline = text: if text == "" || lib.hasSuffix "\n" text then text else text + "\n";

}
