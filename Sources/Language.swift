import AppKit

enum Language: Int, CaseIterable {
    case plain = 0, json, javascript, html, css, php, xml, markdown, python, sql, yaml, shell,
         csharp, java, cpp, go, rust, swift, config

    var displayName: String {
        switch self {
        case .plain: return "Plain Text"
        case .json: return "JSON"
        case .javascript: return "JavaScript / TypeScript"
        case .html: return "HTML"
        case .css: return "CSS / SCSS / LESS"
        case .php: return "PHP"
        case .xml: return "XML"
        case .markdown: return "Markdown"
        case .python: return "Python"
        case .sql: return "SQL"
        case .yaml: return "YAML"
        case .shell: return "Shell (Bash / Zsh)"
        case .csharp: return "C#"
        case .java: return "Java"
        case .cpp: return "C / C++"
        case .go: return "Go"
        case .rust: return "Rust"
        case .swift: return "Swift"
        case .config: return "INI / TOML / .env"
        }
    }

    /// Short name for the status bar.
    var shortName: String {
        switch self {
        case .javascript: return "JavaScript"
        case .css: return "CSS"
        case .shell: return "Shell"
        case .config: return "Config"
        default: return displayName
        }
    }

    var defaultExtension: String {
        switch self {
        case .plain: return "txt"
        case .json: return "json"
        case .javascript: return "js"
        case .html: return "html"
        case .css: return "css"
        case .php: return "php"
        case .xml: return "xml"
        case .markdown: return "md"
        case .python: return "py"
        case .sql: return "sql"
        case .yaml: return "yaml"
        case .shell: return "sh"
        case .csharp: return "cs"
        case .java: return "java"
        case .cpp: return "cpp"
        case .go: return "go"
        case .rust: return "rs"
        case .swift: return "swift"
        case .config: return "ini"
        }
    }

    enum CommentStyle {
        case line(String)
        case block(String, String)
    }

    var commentStyle: CommentStyle? {
        switch self {
        case .plain, .json: return nil
        case .javascript, .php, .csharp, .java, .cpp, .go, .rust, .swift: return .line("//")
        case .python, .shell, .yaml, .config: return .line("#")
        case .sql: return .line("--")
        case .css: return .block("/*", "*/")
        case .html, .xml, .markdown: return .block("<!--", "-->")
        }
    }

    /// Languages where Return after `{`, `[` or `(` adds an indent level.
    var usesBraces: Bool {
        switch self {
        case .json, .javascript, .css, .php, .csharp, .java, .cpp, .go, .rust, .swift: return true
        default: return false
        }
    }

    // MARK: Detection

    static func detect(for url: URL?) -> Language {
        guard let url = url else { return .plain }
        let name = url.lastPathComponent.lowercased()
        switch name {
        case ".bashrc", ".zshrc", ".bash_profile", ".profile", ".zprofile", ".zshenv", ".envrc",
             "makefile", "gnumakefile", "dockerfile", "containerfile", "podfile", "gemfile", "procfile":
            return .shell
        case ".env", ".gitignore", ".gitattributes", ".gitconfig", ".editorconfig", ".npmrc",
             ".dockerignore", ".gitmodules", ".prettierrc", ".htaccess":
            return .config
        case ".babelrc", ".eslintrc":
            return .json
        default:
            break
        }
        if name.hasPrefix(".env.") || name.hasPrefix("dockerfile.") { return name.hasPrefix(".env.") ? .config : .shell }

        switch url.pathExtension.lowercased() {
        case "json", "jsonc", "json5", "geojson", "webmanifest", "jsonl", "ndjson", "har", "babelrc":
            return .json
        case "js", "mjs", "cjs", "jsx", "ts", "tsx", "mts", "cts":
            return .javascript
        case "html", "htm", "xhtml", "shtml", "vue", "svelte", "hbs", "handlebars", "ejs", "cshtml", "razor", "erb":
            return .html
        case "css", "scss", "sass", "less", "styl":
            return .css
        case "php", "phtml", "php3", "php4", "php5", "php7", "php8", "phps", "inc":
            return .php
        case "xml", "xsd", "xsl", "xslt", "svg", "plist", "csproj", "vbproj", "fsproj", "sln", "props",
             "targets", "config", "resx", "xaml", "rss", "atom", "wsdl", "pom", "nuspec", "storyboard", "xib", "gpx", "kml":
            return .xml
        case "md", "markdown", "mdown", "mkd", "mdx":
            return .markdown
        case "py", "pyw", "pyi", "pyx", "gyp":
            return .python
        case "sql", "psql", "pgsql", "mysql", "ddl", "dml":
            return .sql
        case "yaml", "yml":
            return .yaml
        case "sh", "bash", "zsh", "ksh", "command", "tool", "mk", "dockerfile":
            return .shell
        case "cs", "csx":
            return .csharp
        case "java", "kt", "kts", "gradle", "groovy", "scala":
            return .java
        case "c", "h", "cpp", "cc", "cxx", "c++", "hpp", "hh", "hxx", "m", "mm", "ino":
            return .cpp
        case "go":
            return .go
        case "rs":
            return .rust
        case "swift":
            return .swift
        case "ini", "cfg", "conf", "cnf", "toml", "env", "properties", "prefs", "reg", "desktop", "service":
            return .config
        default:
            return .plain
        }
    }

    /// Guesses a language from content (shebang, XML/HTML prologue, or whole-document JSON).
    static func sniff(_ text: NSString) -> Language? {
        let head = text.substring(with: NSRange(location: 0, length: min(text.length, 400)))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !head.isEmpty else { return nil }
        let lower = head.lowercased()
        if head.hasPrefix("#!") {
            let first = String(lower.prefix { $0 != "\n" })
            if first.contains("python") { return .python }
            if first.contains("node") || first.contains("deno") || first.contains("bun") { return .javascript }
            if first.contains("php") { return .php }
            if first.contains("sh") { return .shell }
            return nil
        }
        if lower.hasPrefix("<?php") { return .php }
        if lower.hasPrefix("<?xml") { return .xml }
        if lower.hasPrefix("<!doctype html") || lower.hasPrefix("<html") { return .html }
        if looksLikeJSON(text) { return .json }
        return nil
    }

    /// True when the whole text parses as JSON.
    static func looksLikeJSON(_ text: NSString) -> Bool {
        let n = text.length
        guard n >= 2, n < 2_000_000 else { return false }
        var i = 0
        while i < n, let scalar = UnicodeScalar(text.character(at: i)),
              CharacterSet.whitespacesAndNewlines.contains(scalar) { i += 1 }
        guard i < n else { return false }
        let first = text.character(at: i)
        guard first == 0x7B || first == 0x5B else { return false }   // { or [
        guard let data = (text as String).data(using: .utf8) else { return false }
        return (try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])) != nil
    }
}
