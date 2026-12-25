// Copyright (C) 2025 Toit contributors.
// Use of this source code is governed by a MIT-style license that can be found
// in the LICENSE file.

import io

import .node

class Renderer implements Visitor:
  main-template/List  // Of Node.
  partials/Map  // String to List of Node.
  inputs/List := []  // The input stack. New section push their specialization.
  indentation/string := ""  // The current indentation.
  strict/bool
  inheritance-stack := []  // Of List of PartialInheritanceNode.
  output_/io.Buffer := io.Buffer
  /**
  Whether the next node is at the start of a line of its template.
  If yes, then the current $indentation must be written before the node.
  */
  at-line-start_/bool := true

  constructor .main-template .partials input --.strict=false:
    inputs.add input

  render -> string:
    output_ = io.Buffer
    at-line-start_ = true
    render-nodes main-template
    return output_.bytes.to-string

  render-nodes nodes/List -> none:
    nodes.do: | node/Node | node.accept this

  write-indentation_ -> none:
    if not at-line-start_: return
    output_.write indentation
    at-line-start_ = false

  visit-text node/TextNode -> none:
    // The parser creates a new text node for each line.
    write-indentation_
    output_.write node.text
    at-line-start_ = node.text.ends-with "\n"

  visit-variable node/VariableNode -> none:
    write-indentation_
    value := lookup-value node.name
    if value == null: return
    // The lines of the value are not indented.
    output_.write (node.escape ? html-escape "$value" : "$value")

  visit-section node/SectionNode -> none:
    if not node.is-standalone: write-indentation_
    value := lookup-value node.name
    if node.inverted:
      if not value or (value is List and value.is-empty) or (value is Map and value.is-empty):
        render-nodes node.children
    else if value is bool:
      if value: render-nodes node.children
    else if value is List:
      value.do: | item | render-nodes-with-context node.children item
    else if value:
      render-nodes-with-context node.children value

  render-partial partial-name/string node/PartialNode -> none:
    if not node.is-standalone: write-indentation_
    partial-template := partials.get partial-name
    if not partial-template:
      if strict:
        throw "Partial not found: $partial-name"
      return
    old-indentation := indentation
    indentation += node.indentation
    render-nodes partial-template
    indentation = old-indentation
    // The line break after a standalone tag isn't part of the output, but the
    // next node is still at the start of a line.
    at-line-start_ = node.is-standalone

  visit-partial-concrete node/PartialConcreteNode -> none:
    render-partial node.name node

  visit-partial-dynamic node/PartialDynamicNode -> none:
    partial-name := lookup-value node.partial-field
    if not partial-name:
      if strict:
        throw "Partial field not found: $node.partial-field"
      if not node.is-standalone: write-indentation_
      return
    render-partial partial-name node

  is-indentation-char c/int -> bool:
    return c == ' ' or c == '\t'

  extract-line-indentation text/string -> string:
    for i := 0; i < text.size; i++:
      c := text.at --raw i
      if not is-indentation-char c: return text[..i]
    return text

  merge-indentation indent1/string? indent2/string -> string:
    if not indent1: return indent2
    if indent2.size < indent1.size:
      tmp := indent1
      indent1 = indent2
      indent2 = tmp
    for i := 0; i < indent1.size; i++:
      if (indent1.at --raw i) != (indent2.at --raw i): return indent1[..i]
    return indent1

  extract-indentation text/string -> string:
    indent/string? := null
    while true:
      indent = merge-indentation indent (extract-line-indentation text)
      if indent == "": return ""
      next-line := text.index-of "\n"
      if next-line < 0: return indent
      text = text[next-line + 1..]
      if text == "": return indent

  block-indentation node/BlockNode -> string:
    if node.is-standalone and not node.children.is-empty and node.children.first is TextNode:
      return extract-indentation (node.children.first as TextNode).text
    return node.indentation

  replace-indentation text/string --new-indentation -> string:
    text-indentation := extract-indentation text
    if text-indentation == new-indentation: return text
    text = text.trim --left text-indentation
    text = new-indentation + text
    text = text.replace --all "\n$text-indentation" "\n$new-indentation"
    if text.ends-with "\n$new-indentation":
      text = text[..text.size - new-indentation.size]
    return text

  visit-block node/BlockNode -> none:
    name := node.name
    render-node := node
    for i := inheritance-stack.size - 1; i >= 0; i--:
      inheritance/PartialInheritanceNode := inheritance-stack[i]
      inheritance.overridden.get name --if-present=: render-node = it

    if render-node == node:
      if not node.is-standalone:
        write-indentation_
        // The parser removes the whitespace in front of the block.
        output_.write node.indentation
      render-nodes node.children
      return

    // The block was replaced.
    // Render the replacement on its own, and switch the indentation.
    is-first-on-line := at-line-start_
    old-output := output_
    old-indentation := indentation
    output_ = io.Buffer
    indentation = ""
    at-line-start_ = true
    render-nodes render-node.children
    replacement := output_.bytes.to-string
    output_ = old-output
    indentation = old-indentation

    if replacement == "":
      // Nothing was written, so we are still at the same place of the line.
      at-line-start_ = is-first-on-line
      if not node.is-standalone:
        write-indentation_
        output_.write node.indentation
      return

    node-indentation := indentation + (block-indentation node)
    replacement = replace-indentation replacement --new-indentation=node-indentation
    if not is-first-on-line: replacement = replacement[node-indentation.size..]
    output_.write replacement

  visit-partial-inheritance node/PartialInheritanceNode -> none:
    inheritance-stack.add node
    render-partial node.name node
    inheritance-stack.resize (inheritance-stack.size - 1)

  render-nodes-with-context nodes/List context/any -> none:
    inputs.add context
    render-nodes nodes
    inputs.resize (inputs.size - 1)

  lookup-value name/string -> any:
    not-found := :
      if not strict: return null
      throw "Key not found: $name"

    if name == ".":
      return inputs.last

    name-parts := name.split "."
    first := name-parts.first
    // The first lookup must go up the stack if it can't find the entry.
    current/any := null
    for i := inputs.size - 1; i >= 0; i--:
      input := inputs[i]
      if input is not Map: continue
      if not (input as Map).contains first: continue
      current = input
      break

    name-parts.do: | part |
      if current is not Map: not-found.call
      current = current.get part --if-absent=not-found
    return current

  html-escape value/string -> string:
    value = value.replace --all "&" "&amp;"
    value = value.replace --all "<" "&lt;"
    value = value.replace --all ">" "&gt;"
    value = value.replace --all "\"" "&quot;"
    value = value.replace --all "'" "&#39;"
    return value

render template/List --partials/Map={:} --input/any --strict/bool=false -> string:
  renderer := Renderer template partials input --strict=strict
  return renderer.render
