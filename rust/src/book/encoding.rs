use bumpalo::Bump;
use encoding_rs::Encoding;
use quick_xml::XmlVersion;
use quick_xml::escape::resolve_predefined_entity;
use quick_xml::events::BytesStart;

pub(crate) fn get_xml_attr(e: &BytesStart<'_>, name: &[u8]) -> Option<String> {
    let attr = e.try_get_attribute(name).ok()??;
    Some(String::from_utf8_lossy(&attr.value).into_owned())
}

/// Resolve XML character entities before a value is used as a URI or path.
/// Otherwise `java&#x0A;script:` can evade a scheme policy that sees only the
/// raw attribute bytes.
pub(crate) fn get_normalized_xml_attr(e: &BytesStart<'_>, name: &[u8]) -> Option<String> {
    e.try_get_attribute(name)
        .ok()??
        .normalized_value(XmlVersion::Implicit1_0)
        .ok()
        .map(|value| value.into_owned())
}

/// Resolve an entity that `quick-xml` reports as a separate `GeneralRef` event.
/// Unknown entities stay literal so malformed input remains visible.
pub(crate) fn decode_general_ref(reference: &[u8]) -> String {
    let name = String::from_utf8_lossy(reference);
    let decoded = if let Some(number) = name.strip_prefix('#') {
        match number.strip_prefix(['x', 'X']) {
            Some(hex) => u32::from_str_radix(hex, 16).ok(),
            None => number.parse().ok(),
        }
        .and_then(char::from_u32)
        .map(String::from)
    } else if name.eq_ignore_ascii_case("nbsp") {
        Some('\u{a0}'.to_string())
    } else {
        resolve_predefined_entity(&name).map(str::to_owned)
    };
    decoded.unwrap_or_else(|| format!("&{name};"))
}

/// Get an attribute value allocated in a Bump arena (no individual heap dealloc).
/// Returns `None` if attribute is missing.
#[allow(dead_code)]
pub(crate) fn get_xml_attr_arena<'a>(
    e: &BytesStart<'_>,
    name: &[u8],
    arena: &'a Bump,
) -> Option<&'a str> {
    let attr = e.try_get_attribute(name).ok()??;
    let value = String::from_utf8_lossy(&attr.value);
    Some(match value {
        std::borrow::Cow::Borrowed(s) => arena.alloc_str(s),
        std::borrow::Cow::Owned(s) => arena.alloc_str(&s),
    })
}

/// Get class attribute value in a Bump arena.
pub(crate) fn get_class_attr_arena<'a>(e: &BytesStart<'_>, arena: &'a Bump) -> Option<&'a str> {
    for attr in e.attributes().flatten() {
        if attr.key.local_name().as_ref() == b"class" {
            let value = String::from_utf8_lossy(&attr.value);
            return Some(match value {
                std::borrow::Cow::Borrowed(s) => arena.alloc_str(s),
                std::borrow::Cow::Owned(s) => arena.alloc_str(&s),
            });
        }
    }
    None
}

/// Check if an attribute equals a byte-string value (no allocation).
pub(crate) fn attr_eq(e: &BytesStart<'_>, name: &[u8], expected: &[u8]) -> bool {
    e.try_get_attribute(name)
        .ok()
        .flatten()
        .is_some_and(|attr| attr.value.as_ref() == expected)
}

pub(crate) fn is_utf16_label(label: &str) -> bool {
    encoding_rs::Encoding::for_label(label.as_bytes()).is_some_and(|encoding| {
        encoding == encoding_rs::UTF_16LE || encoding == encoding_rs::UTF_16BE
    })
}

/// Extract an ASCII XML declaration encoding without scanning an unbounded
/// resource. A declaration that can be read this way is not in UTF-16, whatever
/// it says.
pub(crate) fn xml_declared_encoding(bytes: &[u8]) -> Option<&str> {
    let declaration_end = bytes
        .get(..bytes.len().min(1024))?
        .windows(2)
        .position(|window| window == b"?>")?;
    let declaration = std::str::from_utf8(&bytes[..declaration_end]).ok()?;
    let lower = declaration.to_ascii_lowercase();
    let encoding_start = lower.find("encoding")? + "encoding".len();
    let value = declaration[encoding_start..]
        .trim_start()
        .strip_prefix('=')?
        .trim_start();
    let quote = value.chars().next()?;
    if quote != '\'' && quote != '\"' {
        return None;
    }
    let value = &value[quote.len_utf8()..];
    let end = value.find(quote)?;
    Some(&value[..end]).filter(|label| !is_utf16_label(label))
}

pub(crate) fn decode_bytes(bytes: &[u8], encoding_name: &str) -> String {
    let encoding = if encoding_name.eq_ignore_ascii_case("utf-8") {
        encoding_rs::UTF_8
    } else {
        Encoding::for_label(encoding_name.as_bytes()).unwrap_or(encoding_rs::UTF_8)
    };
    let (decoded, _) = encoding.decode_without_bom_handling(bytes);
    // Strip leading BOM if present (decode_without_bom_handling preserves it)
    decoded
        .strip_prefix('\u{feff}')
        .unwrap_or(&decoded)
        .to_owned()
}

/// Detect text encoding using chardetng, with BOM/UTF-8 fast-paths.
pub(crate) fn detect_encoding(bytes: &[u8]) -> &'static str {
    // BOM detection
    if bytes.len() >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF {
        return "utf-8";
    }
    if bytes.len() >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE {
        return "utf-16le";
    }
    if bytes.len() >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF {
        return "utf-16be";
    }

    // Fast path: valid UTF-8
    if std::str::from_utf8(bytes).is_ok() {
        return "utf-8";
    }

    // A few broken bytes, or a character cut at the end, do not change the
    // encoding. Text in another encoding has almost no valid UTF-8 pairs.
    let (mut valid, mut broken) = (0usize, 0usize);
    for chunk in bytes.utf8_chunks() {
        valid += chunk.valid().chars().filter(|ch| !ch.is_ascii()).count();
        broken += usize::from(!chunk.invalid().is_empty());
    }
    if broken * 20 <= valid {
        return "utf-8";
    }

    // Statistical detection via chardetng
    let mut detector = chardetng::EncodingDetector::new(chardetng::Iso2022JpDetection::Allow);
    detector.feed(bytes, true);
    let encoding = detector.guess(None, chardetng::Utf8Detection::Allow);
    encoding.name()
}

#[cfg(test)]
mod tests {
    #[test]
    fn a_readable_declaration_is_never_utf16() {
        let declared = super::xml_declared_encoding;
        assert_eq!(declared(b"<?xml version='1.0' encoding='UTF-16'?>"), None);
        assert_eq!(
            declared(b"<?xml version='1.0' encoding='windows-1251'?>"),
            Some("windows-1251")
        );
    }
}
