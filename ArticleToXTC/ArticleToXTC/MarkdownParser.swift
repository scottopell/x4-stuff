//
//  MarkdownParser.swift
//  ArticleToXTC
//
//  Simple Markdown to HTML converter
//

import Foundation

struct MarkdownParser {

    /// Convert Markdown to HTML
    /// Supports: headings, bold, italic, paragraphs, blockquotes, code, links
    static func toHTML(_ markdown: String) -> String {
        var lines = markdown.components(separatedBy: .newlines)
        var html: [String] = []
        var inCodeBlock = false
        var codeBlockContent: [String] = []
        var inBlockquote = false
        var blockquoteContent: [String] = []

        for line in lines {
            // Code blocks
            if line.hasPrefix("```") {
                if inCodeBlock {
                    html.append("<pre><code>\(codeBlockContent.joined(separator: "\n").htmlEscaped())</code></pre>")
                    codeBlockContent = []
                    inCodeBlock = false
                } else {
                    inCodeBlock = true
                }
                continue
            }

            if inCodeBlock {
                codeBlockContent.append(line)
                continue
            }

            // Blockquotes
            if line.hasPrefix("> ") {
                let content = String(line.dropFirst(2))
                if !inBlockquote {
                    inBlockquote = true
                }
                blockquoteContent.append(processInlineMarkdown(content))
                continue
            } else if inBlockquote {
                html.append("<blockquote><p>\(blockquoteContent.joined(separator: " "))</p></blockquote>")
                blockquoteContent = []
                inBlockquote = false
            }

            // Empty lines
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                continue
            }

            // Headings
            if line.hasPrefix("### ") {
                let content = String(line.dropFirst(4))
                html.append("<h3>\(processInlineMarkdown(content))</h3>")
            } else if line.hasPrefix("## ") {
                let content = String(line.dropFirst(3))
                html.append("<h2>\(processInlineMarkdown(content))</h2>")
            } else if line.hasPrefix("# ") {
                let content = String(line.dropFirst(2))
                html.append("<h1>\(processInlineMarkdown(content))</h1>")
            } else {
                // Regular paragraph
                html.append("<p>\(processInlineMarkdown(line))</p>")
            }
        }

        // Close any open blockquote
        if inBlockquote {
            html.append("<blockquote><p>\(blockquoteContent.joined(separator: " "))</p></blockquote>")
        }

        return html.joined(separator: "\n")
    }

    /// Process inline markdown (bold, italic, code, links)
    private static func processInlineMarkdown(_ text: String) -> String {
        var result = text.htmlEscaped()

        // Inline code (before bold/italic to avoid conflicts)
        result = result.replacingOccurrences(
            of: "`([^`]+)`",
            with: "<code>$1</code>",
            options: .regularExpression
        )

        // Bold **text** or __text__
        result = result.replacingOccurrences(
            of: "\\*\\*([^*]+)\\*\\*",
            with: "<strong>$1</strong>",
            options: .regularExpression
        )
        result = result.replacingOccurrences(
            of: "__([^_]+)__",
            with: "<strong>$1</strong>",
            options: .regularExpression
        )

        // Italic *text* or _text_
        result = result.replacingOccurrences(
            of: "\\*([^*]+)\\*",
            with: "<em>$1</em>",
            options: .regularExpression
        )
        result = result.replacingOccurrences(
            of: "(?<!_)_([^_]+)_(?!_)",
            with: "<em>$1</em>",
            options: .regularExpression
        )

        // Links [text](url)
        result = result.replacingOccurrences(
            of: "\\[([^\\]]+)\\]\\(([^)]+)\\)",
            with: "<a href=\"$2\">$1</a>",
            options: .regularExpression
        )

        return result
    }
}

extension String {
    func htmlEscaped() -> String {
        self.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}
