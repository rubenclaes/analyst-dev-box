# Turns `asyncapi diff -f json` output into plain-language changes, classified for CONSUMERS of the events.
# Input:  {"changes": [{action, path, before?, after?, type}, ...]}  (paths are JSON pointers into the
#         dereferenced documents, so one change shows up under components, channels AND operations).
# Output: TSV lines  level <TAB> subject <TAB> what <TAB> detail, deduplicated and sorted
#         level = breaking | review | safe | docs | version

def segs: ltrimstr("/") | split("/") | map(gsub("~1"; "/") | gsub("~0"; "~"));
def short: if . == null then "" elif type == "string" then . else tojson end
          | if length > 60 then .[0:57] + "..." else . end;

# Schema path (after payload/headers) -> {field: "a.b[]", kw: first keyword after the field, at: index after kw}
def schemawalk:
  . as $p
  | reduce range(0; $p | length) as $i ({field: [], kw: null, skip: false, done: false};
      if .done or .skip then .skip = false
      elif $p[$i] == "properties" and $i + 1 < ($p | length) then .field += [$p[$i + 1]] | .skip = true
      elif $p[$i] == "items" then (if (.field | length) == 0 then .field = ["[]"] else .field[-1] += "[]" end)
      elif ($p[$i] | IN("allOf", "oneOf", "anyOf")) then .skip = true
      elif $p[$i] == "schema" and $i == 0 then .            # multi-format payload: payload/schema/...
      else .kw = $p[$i] | .done = true end)
  | {field: (.field | join(".")), kw};

def keys_of: if type == "object" then (keys - ["x-parser-schema-id"] | join(", ")) else short end;

def classify_schema($part):
  . as $c
  | ($c.rest[1:] | schemawalk) as $w
  | ($part + (if $w.field == "" then "" else " " + $w.field end)) as $where
  | if $w.kw == "x-parser-schema-id" or ($w.kw // "" | startswith("x-parser-")) then empty
    elif $w.kw == null then
      if $c.action == "remove" then ["breaking", "removed " + $part + " field", $w.field]
      elif $c.action == "add" then ["safe", "added " + $part + " field", $w.field]
      else ["review", "changed " + $part + " field", $w.field] end
    elif $w.kw == "type" then ["breaking", "type changed", "\($where): \($c.before | short) -> \($c.after | short)"]
    elif $w.kw == "required" then
      if $c.action == "add" then ["safe", "now required", ($c.after | short) + (if $w.field != "" then " (in " + $w.field + ")" else "" end)]
      elif $c.action == "remove" then ["breaking", "no longer required", ($c.before | short) + (if $w.field != "" then " (in " + $w.field + ")" else "" end)]
      elif ($c.before | type) == "string" and ($c.after | type) == "string" then
        ["breaking", "no longer required", ($c.before | short) + (if $w.field != "" then " (in " + $w.field + ")" else "" end)],
        ["safe", "now required", ($c.after | short) + (if $w.field != "" then " (in " + $w.field + ")" else "" end)]
      else ["review", "required list changed", $where] end
    elif $w.kw == "enum" then
      if $c.action == "add" then ["review", "new allowed value", "\($where): \($c.after | short)"]
      elif $c.action == "remove" then ["safe", "value no longer allowed", "\($where): \($c.before | short)"]
      else ["review", "allowed values changed", $where] end
    elif $w.kw == "properties" then
      if $c.action == "add" then ["safe", "added " + $part + " fields", ($c.after | keys_of)]
      elif $c.action == "remove" then ["breaking", "removed " + $part + " fields", ($c.before | keys_of)]
      else ["review", "fields changed", $where] end
    elif ($w.kw | IN("description", "title", "examples", "example", "summary", "x-parser-schema-id")) or ($w.kw | startswith("x-")) then
      ["docs", "description/examples changed", $where]
    else ["review", "\($w.kw) changed", "\($where): \($c.before | short) -> \($c.after | short)"] end;

[ .changes[]
  | . as $c
  | ($c.path | segs) as $s
  | if $s[0] == "info" and $s[1] == "version" then
      {level: "version", subject: "", what: ($c.before | short), detail: ($c.after | short)}
    elif ($s[0] == "components" and $s[1] == "messages" and ($s | length) >= 3)
      or ($s[0] == "channels" and $s[2] == "messages" and ($s | length) >= 4) then
      (if $s[0] == "components" then {msg: $s[2], rest: $s[3:]} else {msg: $s[3], rest: $s[4:]} end) as $m
      | ($c + {rest: $m.rest}) as $cc
      | if ($m.rest | length) == 0 then
          if $c.action == "remove" then {level: "breaking", subject: $m.msg, what: "message removed", detail: ""}
          elif $c.action == "add" then {level: "safe", subject: $m.msg, what: "message added", detail: ""}
          else {level: "review", subject: $m.msg, what: "message changed", detail: ""} end
        elif ($m.rest[0] | IN("payload", "headers")) then
          ($cc | classify_schema(if $m.rest[0] == "payload" then "payload" else "header" end)) as $r
          | {level: $r[0], subject: $m.msg, what: $r[1], detail: $r[2]}
        elif $m.rest[0] == "contentType" then
          {level: "breaking", subject: $m.msg, what: "content type changed", detail: "\($c.before | short) -> \($c.after | short)"}
        else {level: "docs", subject: $m.msg, what: "description/examples changed", detail: ($m.rest | join("."))} end
    elif $s[0] == "channels" and ($s | length) == 2 then
      {level: (if $c.action == "remove" then "breaking" elif $c.action == "add" then "safe" else "review" end),
       subject: $s[1], what: ("channel " + (if $c.action == "edit" then "changed" else $c.action + (if $c.action == "add" then "ed" else "d" end) end)), detail: ""}
    elif $s[0] == "channels" and $s[2] == "address" then
      {level: "breaking", subject: $s[1], what: "channel address changed", detail: "\($c.before | short) -> \($c.after | short)"}
    elif $s[0] == "operations" and ($s | length) == 2 then
      {level: (if $c.action == "remove" then "breaking" else "safe" end), subject: $s[1],
       what: ("operation " + (if $c.action == "remove" then "removed" else "added" end)), detail: ""}
    elif $s[0] == "operations" and $s[2] == "action" then
      {level: "breaking", subject: $s[1], what: "operation action changed", detail: "\($c.before | short) -> \($c.after | short)"}
    elif $s[0] == "operations" or $s[0] == "components" or ($s[0] == "channels") then empty   # duplicates of message changes
    elif ($s[0] | IN("info", "tags", "externalDocs")) then {level: "docs", subject: "", what: "document info changed", detail: ($s | join("."))}
    else {level: "review", subject: "", what: "changed", detail: $c.path} end
]
| unique_by([.level, .subject, .what, .detail])
| sort_by(.level as $l | (["breaking", "review", "safe", "docs", "version"] | index($l)), .subject, .what, .detail)
| .[] | [.level, .subject, .what, .detail] | @tsv
