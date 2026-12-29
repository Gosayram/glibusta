//! Closes, drops and escapes markup so that a damaged book can still be read.

use quick_xml::Reader;
use quick_xml::events::Event;
use regex::Regex;
use std::borrow::Cow;
use std::sync::LazyLock;

/// A real book is far flatter; the search through open tags stays cheap.
const MAX_OPEN_TAGS: usize = 512;

/// `<` that starts no tag: "a < b", "<Имя>".
static BARE_LESS_THAN_RE: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"<([^A-Za-z_/!?]|$)").unwrap());

/// Tags that hold no text and are often left open.
fn is_void(tag: &str) -> bool {
    [
        "br",
        "hr",
        "img",
        "image",
        "empty-line",
        "meta",
        "link",
        "input",
        "col",
        "wbr",
    ]
    .iter()
    .any(|name| tag.eq_ignore_ascii_case(name))
}

/// Returns the text with every tag closed in the right order, up to the end of
/// the root element. `None` when the nesting is too deep for a book.
pub(crate) fn repair_xml(text: &str) -> Option<String> {
    let text: Cow<'_, str> = BARE_LESS_THAN_RE.replace_all(text, "&lt;$1");
    let mut reader = Reader::from_str(&text);
    let config = reader.config_mut();
    config.trim_text(false);
    config.allow_dangling_amp = true;
    config.check_end_names = false;
    config.allow_unmatched_ends = true;

    let mut output = String::with_capacity(text.len() + 64);
    let mut open: Vec<String> = Vec::new();
    let close_to = |output: &mut String, open: &mut Vec<String>, depth: usize| {
        for tag in open.drain(depth..).rev() {
            output.push_str("</");
            output.push_str(&tag);
            output.push('>');
        }
    };
    loop {
        let start = reader.buffer_position() as usize;
        let event = reader.read_event();
        let raw = text.get(start..reader.buffer_position() as usize)?;
        match event {
            Ok(Event::Start(e)) => {
                let tag = String::from_utf8_lossy(e.name().as_ref()).into_owned();
                if is_void(&tag) {
                    output.push_str(raw.strip_suffix('>')?);
                    output.push_str("/>");
                    continue;
                }
                // A paragraph cannot hold another one: the first was not closed.
                if tag.eq_ignore_ascii_case("p") {
                    if let Some(depth) =
                        open.iter().rposition(|name| name.eq_ignore_ascii_case("p"))
                    {
                        close_to(&mut output, &mut open, depth);
                    }
                }
                if open.len() >= MAX_OPEN_TAGS {
                    return None;
                }
                output.push_str(raw);
                open.push(tag);
            }
            Ok(Event::End(e)) => {
                let name = e.name();
                let Some(depth) = open
                    .iter()
                    .rposition(|tag| tag.as_bytes().eq_ignore_ascii_case(name.as_ref()))
                else {
                    continue;
                };
                close_to(&mut output, &mut open, depth);
                if open.is_empty() {
                    break;
                }
            }
            // The rest is a tag, a comment or a section that never ends.
            Ok(Event::Eof) | Err(_) => break,
            Ok(_) => output.push_str(raw),
        }
    }
    close_to(&mut output, &mut open, 0);
    Some(output)
}

#[cfg(test)]
mod tests {
    use super::repair_xml;

    #[test]
    fn closes_drops_and_escapes_broken_markup() {
        for (broken, repaired) in [
            (
                "<a><p><i>x</p><p>y</p></a>",
                "<a><p><i>x</i></p><p>y</p></a>",
            ),
            ("<a><b><i>x</b></i>y</a>", "<a><b><i>x</i></b>y</a>"),
            (
                "<a>x<br>y<img src=\"1\"></a>",
                "<a>x<br/>y<img src=\"1\"/></a>",
            ),
            ("<a><p>x<p>y</a>", "<a><p>x</p><p>y</p></a>"),
            ("<a>1 < 2 & <Имя></a>", "<a>1 &lt; 2 & &lt;Имя></a>"),
            ("<a><p>x</p></b></a>tail", "<a><p>x</p></a>"),
            (
                "<?xml version=\"1.0\"?><a><p>cut he",
                "<?xml version=\"1.0\"?><a><p>cut he</p></a>",
            ),
            ("<a><p>x</p><im", "<a><p>x</p></a>"),
        ] {
            assert_eq!(repair_xml(broken).as_deref(), Some(repaired), "{broken}");
        }
        assert_eq!(repair_xml(&"<a>".repeat(100_000)), None);
    }
}
