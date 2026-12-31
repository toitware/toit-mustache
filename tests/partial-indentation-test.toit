// Copyright (C) 2026 Toit contributors.
// Use of this source code is governed by a Zero-Clause BSD license that can
// be found in the tests/LICENSE file.

import expect show *
import mustache

INPUT ::= {"yes": true, "list": [1, 2], "lines": "a\nb"}

main:
  test-sections
  test-nested-partials
  test-blocks
  test-unclosed-tags
  test-many-nodes

check expected/string template/string partials/Map={:}:
  parsed-partials := partials.map: | _ partial/string | mustache.parse partial
  expect-equals expected
      mustache.render (mustache.parse template) --input=INPUT --partials=parsed-partials

test-sections:
  // A section in the middle of a line.
  check "  a b c\n" "  {{>p}}\n" {"p": "a {{#yes}}b{{/yes}} c\n"}
  check "  bc\n" "  {{>p}}\n" {"p": "{{#yes}}b{{/yes}}c\n"}
  check "  a  c\n" "  {{>p}}\n" {"p": "a {{^yes}}b{{/yes}} c\n"}
  // Sections with their own lines.
  check "  x\n  [1]\n  [2]\n  y\n" "  {{>p}}\n" {"p": "x\n{{#list}}\n[{{.}}]\n{{/list}}\ny\n"}
  check "  z\n  y\n" "  {{>p}}\n" {"p": "{{#yes}}\nz\n{{/yes}}\ny\n"}
  check "  y\n" "  {{>p}}\n" {"p": "{{^yes}}\nz\n{{/yes}}\ny\n"}
  // The lines of a value are not indented.
  check "  a\nb\n  y\n" "  {{>p}}\n" {"p": "{{lines}}\ny\n"}

test-nested-partials:
  check "  x\n    z\n  y\n" "  {{>p}}\n" {"p": "x\n  {{>q}}\ny\n", "q": "z\n"}
  check "  x\n  z\n  y\n" "  {{>p}}\n" {"p": "x\n{{>q}}\ny\n", "q": "z\n"}
  check "  x z y\n" "  {{>p}}\n" {"p": "x {{>q}} y\n", "q": "z"}
  check "  z y\n" "  {{>p}}\n" {"p": "{{>q}} y\n", "q": "z"}
  check "  x\n  y\n" "  {{>p}}\n" {"p": "x\n{{>missing}}\ny\n"}

test-blocks:
  // The default content.
  check "  x\n" "  {{\$a}}x{{/a}}\n"
  check "  <b>x</b>\n" "  {{>p}}\n" {"p": "<b>{{\$a}}x{{/a}}</b>\n"}
  check "  x\n  y\n" "  {{>p}}\n" {"p": "{{\$a}}\nx\n{{/a}}\ny\n"}
  // Replaced content.
  template := "  {{<p}}\n{{\$a}}new{{/a}}\n  {{/p}}\n"
  check "  <b>new</b>\n" template {"p": "<b>{{\$a}}x{{/a}}</b>\n"}
  check "    new\n  y\n" template {"p": "  {{\$a}}x{{/a}}\ny\n"}
  // Replaced with nothing.
  empty := "  {{<p}}\n{{\$a}}{{/a}}\n  {{/p}}\n"
  check "  <b></b>\n" empty {"p": "<b>{{\$a}}x{{/a}}</b>\n"}
  check "   y\n  z\n" empty {"p": "{{\$a}}x{{/a}} y\nz\n"}
  check "  w\n  y\n" empty {"p": "w\n  {{\$a}}\n  x\n  {{/a}}\ny\n"}

test-unclosed-tags:
  expect-throw "Unclosed tags: a": mustache.parse "{{#a}}"
  expect-throw "Unclosed tags: a": mustache.parse "{{\$a}}"
  expect-throw "Unclosed tags: a, b": mustache.parse "{{<a}}{{\$b}}"

test-many-nodes:
  size := 10_000
  rendered := mustache.render (mustache.parse "{{#rows}}\n<td>{{.}}</td>\n{{/rows}}\n") --input={"rows": List size: 7}
  expect-equals ("<td>7</td>\n" * size) rendered
