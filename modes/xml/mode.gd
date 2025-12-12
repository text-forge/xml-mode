extends TextForgeMode

func _initialize_mode() -> Error:
	_initialize_highlighter()
	comment_delimiters.append({
		"start_key": "<!--",
		"end_key": "-->",
		"line_only": false,
	})
	string_delimiters.append({
		"start_key": "<![",
		"end_key": "]>",
		"line_only": false,
	})
	string_delimiters.append({
		"start_key": '"',
		"end_key": '"',
		"line_only": false,
	})
	string_delimiters.append({
		"start_key": "'",
		"end_key": "'",
		"line_only": false,
	})
	
	_enable_auto_format_feature()
	
	return OK


func _auto_format(text: String) -> String:
	var parser := XMLParser.new()
	var err := parser.open_buffer(text.to_utf8_buffer())
	if err:
		Global.send_notification(
			Global.Notification.ERROR,
			"Failed to parse XML for auto formatting!",
			"Error code: " + str(err)
		)
		return text
	
	var indent_level := 0
	var indent_str := " ".repeat(Global.get_editor().indent_size) if Global.get_editor().indent_use_spaces else "\t"
	var formatted := []

	while parser.read() == OK:
		var new_line := ""
		match parser.get_node_type():
			XMLParser.NODE_ELEMENT:
				new_line = indent_str.repeat(indent_level) + "<" + parser.get_node_name()
				for i in parser.get_attribute_count():
					new_line += " %s=\"%s\"" % [parser.get_attribute_name(i), parser.get_attribute_value(i)]
				if parser.is_empty():
					new_line += "/>"
				else:
					new_line += ">"
					indent_level += 1
			XMLParser.NODE_ELEMENT_END:
				indent_level -= 1
				new_line = indent_str.repeat(indent_level) + "</" + parser.get_node_name() + ">"
			XMLParser.NODE_TEXT:
				var node_text := parser.get_node_data().strip_edges()
				if not node_text.is_empty():
					new_line = indent_str.repeat(indent_level) + node_text
			XMLParser.NODE_COMMENT:
				new_line = indent_str.repeat(indent_level) + "<!--" + parser.get_node_data() + "-->"
			XMLParser.NODE_CDATA:
				new_line = indent_str.repeat(indent_level) + "<![CDATA[%s]]" % parser.get_node_data()
		if not new_line.is_empty():
			formatted.append(new_line)

	return "\n".join(formatted)


func _update_code_completion_options(text: String) -> void:
	var parser := XMLParser.new()
	var err := parser.open_buffer(text.to_utf8_buffer())
	if err:
		return
	
	var tags := []
	
	while parser.read() == OK:
		if parser.get_node_type() in [XMLParser.NODE_ELEMENT, XMLParser.NODE_ELEMENT_END]:
			var node_name := parser.get_node_name()
			if not(node_name.is_empty() or tags.has(node_name)):
				tags.append(node_name)
	
	var color := U.get_syntax_color(U.SyntaxColors.FUNCTION_DEF)
	
	for t in tags:
		Global.get_editor().add_code_completion_option(CodeEdit.KIND_CLASS, "<" + t + ">", t + ">", color, null, null, 0)
		Global.get_editor().add_code_completion_option(CodeEdit.KIND_CLASS, "</" + t + ">", "/" + t + ">", color, null, null, 0)
		Global.get_editor().add_code_completion_option(CodeEdit.KIND_CLASS, "<" + t + "/>", t + "/>", color, null, null, 0)


func _generate_outline(text: String) -> Array:
	var parser = XMLParser.new()
	var err := parser.open_buffer(text.to_utf8_buffer())
	if err:
		return []

	var outline := []
	var stack := []

	while parser.read() == OK:
		match parser.get_node_type():
			XMLParser.NODE_ELEMENT:
				var node_name = parser.get_node_name()
				var line = parser.get_current_line()
				var node := [node_name, line]

				if stack.size() > 0:
					stack[-1].append(node)
				else:
					outline.append(node)

				if not parser.is_empty():
					stack.append(node)

			XMLParser.NODE_ELEMENT_END:
				if stack.size() > 0:
					stack.pop_back()

	return outline


func _lint_file(text: String) -> Array[Dictionary]:
	var problems: Array[Dictionary] = []
	var parser := XMLParser.new()
	var err := parser.open_buffer(text.to_utf8_buffer())
	if err:
		problems.append({
			"line": 0,
			"column": -1,
			"error": true,
			"title": "Parse error",
			"details": "Failed to parse XML (error code %d)." % err
		})
		return problems
	
	while true:
		var result := parser.read()
		match result:
			OK:
				pass
			ERR_FILE_EOF:
				break
			_:
				problems.append({
					"line": parser.get_current_line(),
					"column": -1,
					"error": true,
					"title": "Malformed XML",
					"details": "Unexpected parse error code %d." % result
				})
				break
		match parser.get_node_type():
			XMLParser.NODE_ELEMENT:
				if parser.get_node_name().is_empty():
					problems.append({
						"line": parser.get_current_line(),
						"column": -1,
						"error": true,
						"title": "Empty tag name",
						"details": "An element with no name found."
					})
	return problems


func _initialize_highlighter() -> void:
	syntax_highlighter = CodeHighlighter.new()
	syntax_highlighter.number_color = U.get_syntax_color(U.SyntaxColors.NUMBER)
	syntax_highlighter.symbol_color = U.get_syntax_color(U.SyntaxColors.SYMBOL)
	syntax_highlighter.function_color = Color.WHITE
	syntax_highlighter.member_variable_color = U.get_syntax_color(U.SyntaxColors.MEMBER)
	syntax_highlighter.add_color_region('<!--', '-->', U.get_syntax_color(U.SyntaxColors.COMMENT), false)
	syntax_highlighter.add_color_region('"', '"', U.get_syntax_color(U.SyntaxColors.STRING), false)
	syntax_highlighter.add_color_region("'", "'", U.get_syntax_color(U.SyntaxColors.STRING), false)
	syntax_highlighter.add_color_region('<', '>', U.get_syntax_color(U.SyntaxColors.FUNCTION_DEF), false)
	syntax_highlighter.add_color_region('<![', ']>', U.get_syntax_color(U.SyntaxColors.STRING), false)
