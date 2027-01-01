pub mod archive;
pub mod cbr;
pub mod cbz;
pub mod djvu;
pub mod docx;
pub mod encoding;
pub mod epub;
pub mod fb2;
pub mod hash;
pub(crate) mod html_parser;
pub mod mobi;
pub(crate) mod repair;
pub mod rtf;
pub mod txt;

pub(crate) use hash::{sha256_hex, sha256_hex_of_file};

/// Stands in `text_align` of a block: on a separator, it is an empty line and not a
/// mark between two scenes; on any other block, there is an empty line before it.
pub(crate) const EMPTY_LINE: &str = "gap:1";

/// Strip schemes the native reader must not navigate (javascript:, vbscript:,
/// data:, file:). HTTP(S) links are presented for explicit user confirmation.
pub(crate) fn sanitize_href(href: &str) -> Option<String> {
    let trimmed = href.trim();
    if trimmed.is_empty() {
        return None;
    }
    if let Some(colon) = trimmed.find(':') {
        let scheme: Vec<u8> = trimmed.as_bytes()[..colon]
            .iter()
            .copied()
            .filter(|byte| !byte.is_ascii_whitespace() && !byte.is_ascii_control())
            .map(|byte| byte.to_ascii_lowercase())
            .collect();
        if matches!(
            scheme.as_slice(),
            b"javascript" | b"vbscript" | b"data" | b"file"
        ) {
            return None;
        }
    }
    Some(trimmed.to_string())
}

/// Collapse whitespace + normalize typography (dashes, quotes, ellipsis).
pub(crate) fn normalize_whitespace(text: &str) -> String {
    let mut result = String::with_capacity(text.len());
    let mut prev_was_space = true; // true → skip leading whitespace
    let mut has_typo_chars = false;

    for ch in text.chars() {
        match ch {
            '\r' => continue,
            '\n' | ' ' | '\t' => {
                if !prev_was_space {
                    result.push(' ');
                }
                prev_was_space = true;
            }
            _ => {
                prev_was_space = false;
                if ch == '-' || ch == '.' || ch == '"' {
                    has_typo_chars = true;
                }
                result.push(ch);
            }
        }
    }

    if result.is_empty() {
        return result;
    }

    // Trim trailing whitespace
    let trimmed_len = result.trim_end().len();
    result.truncate(trimmed_len);

    if has_typo_chars {
        normalize_typography(&result)
    } else {
        result
    }
}

/// Normalize Russian/English typography (single-pass):
/// - " - " → " — " and "--" → "—"
/// - "..." → "…"
/// - Straight quotes "..." → «...» (Russian guillemets)
pub(crate) fn normalize_typography(text: &str) -> String {
    // Fast-path: no typographic characters → return as-is
    if !text.bytes().any(|b| b == b'-' || b == b'.' || b == b'"') {
        return text.to_string();
    }
    let bytes = text.as_bytes();
    let mut result = String::with_capacity(bytes.len());
    let mut open_quote = true;
    let mut i = 0;
    while i < bytes.len() {
        // Pattern matching — scan for known sequences
        if bytes[i] == b'-' {
            if i + 1 < bytes.len() && bytes[i + 1] == b'-' {
                // "--" → em dash
                result.push('\u{2014}');
                i += 2;
            } else if i > 0 && bytes[i - 1] == b' ' && i + 1 < bytes.len() && bytes[i + 1] == b' ' {
                // " - " → " — " (leading space already copied, push just "\u{2014} ")
                result.push_str("\u{2014} ");
                i += 2; // skip past the trailing space
            } else {
                let (ch, adv) = copy_char(text, i);
                result.push_str(ch);
                i = adv;
            }
        } else if i + 2 < bytes.len()
            && bytes[i] == b'.'
            && bytes[i + 1] == b'.'
            && bytes[i + 2] == b'.'
        {
            // "..." → "…"
            result.push('\u{2026}');
            i += 3;
        } else if bytes[i] == b'"' {
            if open_quote {
                result.push('\u{00AB}');
            } else {
                result.push('\u{00BB}');
            }
            open_quote = !open_quote;
            i += 1;
        } else {
            let (ch, adv) = copy_char(text, i);
            result.push_str(ch);
            i = adv;
        }
    }
    result
}

/// Copy a single UTF-8 character at position `i`. Returns (character, next_i).
fn copy_char(text: &str, i: usize) -> (&str, usize) {
    let ch = text[i..].chars().next().expect("index is within text");
    let end = i + ch.len_utf8();
    (&text[i..end], end)
}

/// Insert soft hyphens (U+00AD) at TeX hyphenation break points.
/// Skips words shorter than 3 characters and already-hyphenated words.
pub(crate) fn add_soft_hyphens(text: &str) -> String {
    // ponytail: skip if already processed
    if text.contains('\u{00AD}') {
        return text.to_string();
    }
    let mut result = String::with_capacity(text.len() + text.len() / 5);
    for segment in split_keep_delims(text) {
        if segment.is_empty() {
            continue;
        }
        let first_char = segment.chars().next().unwrap();
        if first_char.is_alphanumeric() {
            let word = segment.to_string();
            let breaks = crate::api::api::hyphenate_word(word);
            if breaks.is_empty() {
                result.push_str(segment);
            } else {
                let bytes = segment.as_bytes();
                let mut last = 0;
                for pos in &breaks {
                    let &pos = pos;
                    if pos > last && pos < bytes.len() {
                        result.push_str(&segment[last..pos]);
                        result.push('\u{00AD}');
                        last = pos;
                    }
                }
                result.push_str(&segment[last..]);
            }
        } else {
            result.push_str(segment);
        }
    }
    result
}

/// Split text into alternating alphanumeric and non-alphanumeric segments.
/// Delimiters (punctuation, spaces) are preserved exactly.
fn split_keep_delims(text: &str) -> Vec<&str> {
    let mut segments = Vec::new();
    let mut start = 0;
    let mut in_alpha = false;
    for (i, ch) in text.char_indices() {
        let is_a = ch.is_alphanumeric();
        if i == start {
            in_alpha = is_a;
        } else if is_a != in_alpha {
            segments.push(&text[start..i]);
            start = i;
            in_alpha = is_a;
        }
    }
    if start < text.len() {
        segments.push(&text[start..]);
    }
    segments
}

/// Collapse multiple whitespace into single spaces and multiple newlines
/// into single newlines, then trim. Skips image/separator blocks.
/// Decodes `%XX`; anything malformed stays as it is.
pub(crate) fn percent_decode(text: &str) -> String {
    let bytes = text.as_bytes();
    let mut decoded = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        let hex = |at: usize| bytes.get(at).and_then(|b| (*b as char).to_digit(16));
        match (bytes[i], hex(i + 1), hex(i + 2)) {
            (b'%', Some(high), Some(low)) => {
                decoded.push((high * 16 + low) as u8);
                i += 3;
            }
            (byte, ..) => {
                decoded.push(byte);
                i += 1;
            }
        }
    }
    String::from_utf8(decoded).unwrap_or_else(|_| text.to_string())
}

pub(crate) fn collapse_whitespace(text: &str) -> String {
    let mut result = String::with_capacity(text.len());
    let mut prev_was_space = true;
    let mut consecutive_newlines = 0u32;

    for ch in text.chars() {
        match ch {
            '\r' => continue,
            '\n' => {
                consecutive_newlines += 1;
                if consecutive_newlines <= 1 {
                    result.push('\n');
                }
                prev_was_space = true;
            }
            ' ' | '\t' | '\x0C' => {
                if !prev_was_space {
                    result.push(' ');
                }
                prev_was_space = true;
            }
            _ => {
                consecutive_newlines = 0;
                prev_was_space = false;
                result.push(ch);
            }
        }
    }

    // Trim trailing whitespace
    let trimmed = result.trim_end();
    if trimmed.len() == result.len() {
        result
    } else {
        trimmed.to_string()
    }
}

/// Collapse source line wrapping and indentation across the spans of one
/// paragraph, keeping the single space between neighbouring inline tags.
pub(crate) fn collapse_span_whitespace(spans: &mut Vec<crate::api::models::RichSpan>) {
    let mut after_space = true;
    for span in spans.iter_mut() {
        if span.line_break {
            after_space = true;
            continue;
        }
        span.text.retain(|ch| {
            let is_space = ch.is_ascii_whitespace();
            let keep = !(is_space && after_space);
            after_space = is_space;
            keep
        });
        span.text = span.text.replace(|ch: char| ch.is_ascii_whitespace(), " ");
    }
    while let Some(last) = spans.last_mut() {
        last.text.truncate(last.text.trim_end_matches(' ').len());
        if !last.text.is_empty() {
            break;
        }
        spans.pop();
    }
    spans.retain(|span| !span.text.is_empty());
}

/// Add soft hyphens to the text the reader renders. Rich spans get the same
/// ones, so that offsets in `text` and in the rendered spans stay equal.
fn hyphenate_block(block: &mut crate::api::models::ReaderBlock) {
    let hyphenated = add_soft_hyphens(&block.text);
    if let Some(spans) = block.rich_spans.as_mut() {
        if spans
            .iter()
            .flat_map(|s| s.text.chars())
            .eq(block.text.chars())
        {
            let mut rest = hyphenated.chars().peekable();
            for span in spans {
                let mut left = span.text.chars().count();
                let mut text = String::with_capacity(span.text.len() + 8);
                while left > 0 || rest.peek() == Some(&'\u{ad}') {
                    let Some(ch) = rest.next() else { break };
                    if ch != '\u{ad}' {
                        left -= 1;
                    }
                    text.push(ch);
                }
                span.text = text;
            }
        }
    }
    block.text = hyphenated;
    for item in block.list_items.iter_mut().flatten() {
        hyphenate_block(item);
    }
}

/// Remove blocks with empty text (whitespace-only) that are not images/separators,
/// and collapse whitespace in text content. Applied after parsing.
pub(crate) fn postprocess_chapters(chapters: &mut [crate::api::models::ReaderChapter]) {
    for chapter in chapters.iter_mut() {
        chapter.blocks.retain(|b| {
            !b.text.trim().is_empty()
                || b.table_rows.is_some()
                || b.list_items.is_some()
                || matches!(
                    b.block_type,
                    crate::api::models::BlockType::Image | crate::api::models::BlockType::Separator
                )
        });
        for block in &mut chapter.blocks {
            if matches!(
                block.block_type,
                crate::api::models::BlockType::Image
                    | crate::api::models::BlockType::Separator
                    | crate::api::models::BlockType::Preformatted
            ) {
                continue;
            }
            block.text = collapse_whitespace(&block.text);
            hyphenate_block(block);
        }
    }
}

/// The entry a finished nested entry belongs to. What is nested too deep goes to
/// the last allowed level: reading and dropping such a tree takes stack.
pub(crate) fn nested_parent<T>(open: &mut [T]) -> Option<&mut T> {
    const MAX_NESTING: usize = 64;
    let depth = open.len().min(MAX_NESTING);
    open[..depth].last_mut()
}
