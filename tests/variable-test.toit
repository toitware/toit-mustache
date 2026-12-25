// Copyright (C) 2026 Toit contributors.
// Use of this source code is governed by a Zero-Clause BSD license that can
// be found in the tests/LICENSE file.

import expect show *
import mustache

main:
  expect-equals "a: true" (render "a: {{a}}" { "a": true })
  expect-equals "a: false" (render "a: {{a}}" { "a": false })
  expect-equals "a: false" (render "a: {{{a}}}" { "a": false })
  expect-equals "a: false" (render "a: {{b.a}}" { "b": { "a": false } })
  expect-equals "true,false," (render "{{#list}}{{.}},{{/list}}" { "list": [true, false] })

  // Values that don't exist are still empty.
  expect-equals "a: " (render "a: {{a}}" { "a": null })
  expect-equals "a: " (render "a: {{a}}" {:})

  // A section with 'false' isn't rendered.
  expect-equals "no" (render "{{#a}}yes{{/a}}{{^a}}no{{/a}}" { "a": false })

render template/string input/Map -> string:
  return mustache.render (mustache.parse template) --input=input
