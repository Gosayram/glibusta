use crate::api::models::{
    BookFormat, CoreError, MAX_FILE_SIZE, MAX_IMAGE_SIZE, NORMALIZED_BOOK_SCHEMA_VERSION,
    NormalizedBook, ReaderChapter, TocEntry,
};
use djvu_rs::djvu_document::MmapDocument;
use hyphenation::{Hyphenator, Language, Load, Standard};
use std::collections::HashMap;
use std::collections::hash_map::Entry;
use std::fs;
use std::ops::Deref;
use std::path::Path;
use std::sync::{Arc, LazyLock, Mutex};
use unicode_segmentation::UnicodeSegmentation;

/// The book parsed last: an import is usually followed by opening the same book.
/// Taken out, not copied: the reader has a cache of its own on the disk, and a
/// folder import must not gather books in memory.
static LAST_BOOK: Mutex<Option<(String, NormalizedBook)>> = Mutex::new(None);

fn take_last_book(fingerprint: &str) -> Option<NormalizedBook> {
    let mut last = LAST_BOOK.lock().ok()?;
    match last.take() {
        Some((kept, book)) if kept == fingerprint => Some(book),
        other => {
            *last = other;
            None
        }
    }
}

fn keep_last_book(fingerprint: String, book: &NormalizedBook) {
    if let Ok(mut last) = LAST_BOOK.lock() {
        *last = Some((fingerprint, book.clone()));
    }
}

/// Identifies a source file for caches that must never survive its replacement.
///
/// A path alone is not enough: imports and downloads may overwrite a file while
/// retaining its name. File size plus the modification timestamp are cheap to
/// read before parsing and invalidate both in-memory Moka and disk caches.
fn cache_fingerprint(path: &str) -> Result<String, CoreError> {
    let metadata = std::fs::metadata(path).map_err(|e| CoreError::IoError(e.to_string()))?;
    let modified = metadata
        .modified()
        .map_err(|e| CoreError::IoError(e.to_string()))?;
    let modified_nanos = modified
        .duration_since(std::time::UNIX_EPOCH)
        .map_err(|e| CoreError::IoError(e.to_string()))?
        .as_nanos();
    Ok(format!(
        "{path}:{}:{modified_nanos}:v{NORMALIZED_BOOK_SCHEMA_VERSION}",
        metadata.len()
    ))
}

// ---------------------------------------------------------------------------
// Internal helpers (not FRB-visible)
// ---------------------------------------------------------------------------

fn ext_from_path(path: &str) -> &str {
    Path::new(path)
        .extension()
        .and_then(|e| e.to_str())
        .unwrap_or("")
}

fn detect_format_from_path(path: &str) -> Result<BookFormat, CoreError> {
    let ext = ext_from_path(path);
    let fmt = BookFormat::from_ext(ext);
    if fmt == BookFormat::Unknown {
        return Err(CoreError::UnsupportedFormat(format!(
            "Cannot detect format from extension '.{}'",
            ext
        )));
    }
    Ok(fmt)
}

enum BookBytes {
    #[cfg(not(miri))]
    Mapped(memmap2::Mmap),
    #[cfg(miri)]
    Owned(Vec<u8>),
}

impl Deref for BookBytes {
    type Target = [u8];

    fn deref(&self) -> &[u8] {
        match self {
            #[cfg(not(miri))]
            Self::Mapped(bytes) => bytes,
            #[cfg(miri)]
            Self::Owned(bytes) => bytes,
        }
    }
}

/// Maps a file in production and uses an owned buffer under Miri, which does
/// not implement either file-backed or anonymous memory mappings.
fn map_file(path: &str) -> Result<BookBytes, CoreError> {
    let file = std::fs::File::open(path).map_err(|e| CoreError::IoError(e.to_string()))?;
    let size = file
        .metadata()
        .map_err(|e| CoreError::IoError(e.to_string()))?
        .len();
    if size > MAX_FILE_SIZE {
        return Err(CoreError::IoError(format!(
            "File exceeds maximum supported size: {} bytes (max {} bytes)",
            size, MAX_FILE_SIZE
        )));
    }
    #[cfg(miri)]
    {
        return fs::read(path)
            .map(BookBytes::Owned)
            .map_err(|e| CoreError::IoError(e.to_string()));
    }

    #[cfg(not(miri))]
    unsafe {
        memmap2::Mmap::map(&file)
            .map(BookBytes::Mapped)
            .map_err(|e| CoreError::IoError(e.to_string()))
    }
}

fn dispatch_parse(bytes: &[u8], format: BookFormat) -> Result<NormalizedBook, CoreError> {
    let mut book = match format {
        BookFormat::Fb2 => crate::book::fb2::parse_fb2(bytes, None)
            .map_err(|e| CoreError::ParserFailed(e.to_string())),
        BookFormat::Epub => crate::book::epub::parse_epub(bytes, None)
            .map_err(|e| CoreError::ParserFailed(e.to_string())),
        BookFormat::Txt => crate::book::txt::parse_txt(bytes, None)
            .map_err(|e| CoreError::ParserFailed(e.to_string())),
        BookFormat::Docx => crate::book::docx::parse_docx(bytes, None)
            .map_err(|e| CoreError::ParserFailed(e.to_string())),
        BookFormat::Rtf => crate::book::rtf::parse_rtf(bytes, None)
            .map_err(|e| CoreError::ParserFailed(e.to_string())),
        BookFormat::Mobi | BookFormat::Azw3 | BookFormat::Prc => {
            crate::book::mobi::parse_mobi(bytes, None)
                .map_err(|e| CoreError::ParserFailed(e.to_string()))
        }
        BookFormat::Pdf => Err(CoreError::FeatureDisabled("PDF is drawn by the app".into())),
        BookFormat::Djvu => crate::book::djvu::DjvuEngine::parse_djvu(bytes)
            .map_err(|e| CoreError::ParserFailed(e.to_string())),
        BookFormat::Cbr => Err(CoreError::FeatureDisabled(
            "CBR parsing requires a filesystem path".into(),
        )),
        BookFormat::Cbz => Err(CoreError::FeatureDisabled(
            "CBZ parsing requires a filesystem path".into(),
        )),
        BookFormat::Unknown => Err(CoreError::UnsupportedFormat("unknown".into())),
    }?;
    crate::book::postprocess_chapters(&mut book.chapters);
    Ok(book)
}

// ---------------------------------------------------------------------------
// FRB-visible API — path-based, unified
// ---------------------------------------------------------------------------

/// Read a book from filesystem, detect format by extension, parse into NormalizedBook.
pub fn parse_book(path: String) -> anyhow::Result<NormalizedBook> {
    let fingerprint = cache_fingerprint(&path).map_err(|e| anyhow::anyhow!("{e}"))?;
    if let Some(book) = take_last_book(&fingerprint) {
        return Ok(book);
    }
    let format = detect_format_from_path(&path).map_err(|e| anyhow::anyhow!("{}", e))?;
    // Path-based formats that need filesystem access
    let book = if format == BookFormat::Cbz {
        let book = crate::book::cbz::parse_cbz_path(Path::new(&path))
            .map_err(|e| anyhow::anyhow!("{e}"))?;
        repair_normalized_book(book)
    } else {
        let mmap = map_file(&path).map_err(|e| anyhow::anyhow!("{}", e))?;
        let mut book = dispatch_parse(&mmap, format).map_err(|e| anyhow::anyhow!("{}", e))?;
        book.book_format = format;
        if format == BookFormat::Txt {
            apply_txt_filename_author(&mut book, Path::new(&path));
        }
        fill_metadata_json(&mut book);
        book
    };
    keep_last_book(fingerprint, &book);
    Ok(book)
}

/// TXT has no reliable embedded author metadata.  Use a conservative
/// `Author - Title.txt` filename fallback only for path-based imports and only
/// when the parser did not already provide an author.
fn apply_txt_filename_author(book: &mut NormalizedBook, path: &Path) {
    if !book.authors.is_empty() {
        return;
    }
    let Some(stem) = path.file_stem().and_then(|stem| stem.to_str()) else {
        return;
    };
    let author = [" — ", " – ", " - "]
        .iter()
        .find_map(|separator| stem.split_once(separator).map(|(author, _)| author.trim()))
        .filter(|author| !author.is_empty() && author.chars().any(char::is_alphabetic));
    if let Some(author) = author {
        book.authors.push(author.to_string());
    }
}

/// Calculate SHA-256 hash of a file (first 64KB for speed).
pub fn calculate_hash(path: String) -> anyhow::Result<String> {
    let bytes = map_file(&path)?;
    let limit = 65536.min(bytes.len());
    Ok(crate::book::sha256_hex(&bytes[..limit]))
}

fn chapter_has_renderable_content(chapter: &ReaderChapter) -> bool {
    chapter.blocks.iter().any(|block| {
        !block.text.trim().is_empty()
            || block.image_url.is_some()
            || block.list_items.is_some()
            || block.table_rows.is_some()
            || matches!(
                block.block_type,
                crate::api::models::BlockType::Image
                    | crate::api::models::BlockType::List
                    | crate::api::models::BlockType::Table
            )
    })
}

/// Dart cannot read `metadata` across the bridge, only this JSON copy.
fn fill_metadata_json(book: &mut NormalizedBook) {
    if book.metadata_json.is_some() {
        return;
    }
    let Some(mut metadata) = book.metadata.clone() else {
        return;
    };
    if let Some(fields) = metadata.as_object_mut() {
        // shortcut: the reader would set the whole text in the first font of
        // this list, even a decorative one; pass it on once fonts are per block.
        fields.remove("fonts");
    }
    book.metadata_json = serde_json::to_string(&metadata).ok();
}

fn repair_normalized_book(mut book: NormalizedBook) -> NormalizedBook {
    fill_metadata_json(&mut book);
    // Remove empty chapters and re-index
    let mut new_chapters = Vec::new();
    let mut old_to_new: std::collections::HashMap<i32, i32> = std::collections::HashMap::new();
    for ch in &book.chapters {
        if chapter_has_renderable_content(ch) {
            let new_idx = new_chapters.len() as i32;
            old_to_new.insert(ch.index, new_idx);
            let mut fixed = ch.clone();
            fixed.index = new_idx;
            new_chapters.push(fixed);
        }
    }
    book.chapters = new_chapters;
    // Keep only TOC entries that still point to a retained chapter before
    // deduplication. Reassigning invalid entries to zero could discard the
    // legitimate first chapter entry.
    repair_toc_entries(&mut book.toc, &old_to_new);
    // Deduplicate TOC by chapter_index
    let mut seen = std::collections::HashSet::new();
    book.toc.retain(|t| {
        t.chapter_index >= 0
            && (t.chapter_index as usize) < book.chapters.len()
            && seen.insert(t.chapter_index)
    });
    book
}

fn repair_toc_entries(
    entries: &mut Vec<TocEntry>,
    old_to_new: &std::collections::HashMap<i32, i32>,
) {
    let mut stack: Vec<&mut Vec<TocEntry>> = vec![entries];
    while let Some(current) = stack.pop() {
        current.retain(|entry| old_to_new.contains_key(&entry.chapter_index));
        for entry in current {
            entry.chapter_index = old_to_new[&entry.chapter_index];
            stack.push(&mut entry.children);
        }
    }
}

/// Writes pictures of an archive into [directory] and tells the file of each. The
/// archive is opened and checked once: a comic has thousands of them. One that is
/// damaged is left out.
pub fn extract_archive_assets(
    path: String,
    assets: HashMap<String, String>,
    directory: String,
) -> anyhow::Result<HashMap<String, String>> {
    let bytes = map_file(&path)?;
    let mut zip = crate::book::archive::ZipFile::open_large(&bytes)?;
    let mut files = HashMap::new();
    for (asset_id, file_name) in assets {
        // Names of the archive never become names of files.
        if Path::new(&file_name).components().count() != 1 || file_name == ".." {
            continue;
        }
        let Ok(data) = read_archive_asset(&mut zip, &asset_id) else {
            continue;
        };
        if data.is_empty() {
            continue;
        }
        let target = Path::new(&directory).join(&file_name);
        let part = Path::new(&directory).join(format!("{file_name}.part"));
        // No room on the disk: the text can be read without the picture.
        if fs::write(&part, &data).is_err() || fs::rename(&part, &target).is_err() {
            let _ = fs::remove_file(&part);
            continue;
        }
        files.insert(asset_id, target.to_string_lossy().into_owned());
    }
    Ok(files)
}

#[cfg(test)]
pub(crate) fn asset_for_test(path: String, asset_id: String) -> anyhow::Result<Vec<u8>> {
    let bytes = map_file(&path)?;
    read_archive_asset(
        &mut crate::book::archive::ZipFile::open_large(&bytes)?,
        &asset_id,
    )
}

fn read_archive_asset(
    zip: &mut crate::book::archive::ZipFile<'_>,
    asset_id: &str,
) -> anyhow::Result<Vec<u8>> {
    let requested_name = Path::new(asset_id)
        .file_name()
        .and_then(|name| name.to_str())
        .filter(|name| !name.is_empty())
        .ok_or_else(|| anyhow::anyhow!("Asset ID must include a file name"))?;
    if let Some(entry) = zip.read_file_limited(asset_id, MAX_IMAGE_SIZE)? {
        return Ok(entry);
    }
    let matching_name = zip
        .entry_names()
        .iter()
        .find(|name| {
            Path::new(name).file_name().and_then(|name| name.to_str()) == Some(requested_name)
        })
        .cloned();
    match matching_name {
        Some(name) => zip
            .read_file_limited(&name, MAX_IMAGE_SIZE)?
            .ok_or_else(|| anyhow::anyhow!("Asset '{asset_id}' is no longer available in archive")),
        None => Err(anyhow::anyhow!("Asset '{asset_id}' not found in archive")),
    }
}

/// RCE-19.1: Find word break positions in a word for hyphenation.
/// Returns Vec of byte offsets where breaks can occur (before each grapheme cluster).
static HYPHENATORS: LazyLock<Mutex<HashMap<Language, Standard>>> =
    LazyLock::new(|| Mutex::new(HashMap::new()));

/// RCE-19.2: Hyphenate a word using Knuth-Liang TeX patterns.
/// Returns byte positions where hyphenation is allowed.
/// Falls back to every-grapheme approach when the dictionary is unavailable.
pub fn hyphenate_word(word: String) -> Vec<usize> {
    let graphemes: Vec<&str> = word.graphemes(true).collect();
    let len = graphemes.len();
    if len < 3 {
        return Vec::new();
    }

    // Map language to Language enum for dictionary lookup
    let lang = detect_hyphen_lang(&word);

    if let Ok(mut dictionaries) = HYPHENATORS.lock() {
        let dictionary = match dictionaries.entry(lang) {
            Entry::Occupied(entry) => Some(entry.into_mut()),
            Entry::Vacant(entry) => Standard::from_embedded(lang)
                .ok()
                .map(|dictionary| entry.insert(dictionary)),
        };
        if let Some(dictionary) = dictionary {
            return dictionary.hyphenate(&word).breaks;
        }
    }

    // Fallback: every grapheme break except first and last
    let mut positions = Vec::new();
    let mut byte_offset = 0;
    for (i, g) in graphemes.iter().enumerate() {
        byte_offset += g.len();
        if i >= 1 && i < len - 1 {
            positions.push(byte_offset);
        }
    }
    positions
}

fn detect_hyphen_lang(word: &str) -> Language {
    // Simple heuristic: check for Cyrillic characters → Russian, else English
    if word
        .chars()
        .any(|c| ('\u{0400}'..='\u{04FF}').contains(&c) || c == 'ё' || c == 'Ё')
    {
        Language::Russian
    } else {
        Language::EnglishUS
    }
}

// ---------------------------------------------------------------------------
// CRT-20.4/20.5: DjVu rendering and text extraction via djvu-rs (pure Rust)
// ---------------------------------------------------------------------------

/// CRT-20.4: Render DjVu page to PNG thumbnail.
pub fn render_djvu_thumbnail(
    path: String,
    page_index: usize,
    max_width: usize,
) -> anyhow::Result<Vec<u8>> {
    let document = open_djvu(&path)?;
    crate::book::djvu::render_page_to_png(&document, page_index, max_width as u32)
}

/// The document opened last: every page turn asks for the same one.
static LAST_DJVU: Mutex<Option<(String, Arc<MmapDocument>)>> = Mutex::new(None);

fn open_djvu(path: &str) -> anyhow::Result<Arc<MmapDocument>> {
    let fingerprint = cache_fingerprint(path).map_err(|e| anyhow::anyhow!("{e}"))?;
    if let Ok(last) = LAST_DJVU.lock() {
        if let Some((kept, document)) = last.as_ref() {
            if *kept == fingerprint {
                return Ok(document.clone());
            }
        }
    }
    let document = Arc::new(crate::book::djvu::open_document(Path::new(path))?);
    if let Ok(mut last) = LAST_DJVU.lock() {
        *last = Some((fingerprint, document.clone()));
    }
    Ok(document)
}

/// Get DjVu page count.
pub fn djvu_page_count(path: String) -> anyhow::Result<i32> {
    Ok(open_djvu(&path)?.page_count() as i32)
}

// ---------------------------------------------------------------------------
// ARC-1.1: Opaque BookEngine — data stays in Rust heap
// ---------------------------------------------------------------------------

// ---------------------------------------------------------------------------
// Legacy byte-based API (still needed by some callers)
// ---------------------------------------------------------------------------

fn validate_legacy_input_size(bytes: &[u8], max_size: u64) -> anyhow::Result<()> {
    if bytes.len() as u64 > max_size {
        anyhow::bail!(
            "Book data exceeds maximum size of {} MiB",
            max_size / 1024 / 1024
        );
    }
    Ok(())
}

pub fn parse_fb2(
    bytes: Vec<u8>,
    forced_encoding: Option<String>,
) -> anyhow::Result<NormalizedBook> {
    validate_legacy_input_size(&bytes, MAX_FILE_SIZE)?;
    crate::book::fb2::parse_fb2(&bytes, forced_encoding.as_deref())
        .map_err(|e| anyhow::anyhow!("{}", e))
}

pub fn parse_epub(
    bytes: Vec<u8>,
    forced_encoding: Option<String>,
) -> anyhow::Result<NormalizedBook> {
    validate_legacy_input_size(&bytes, MAX_FILE_SIZE)?;
    crate::book::epub::parse_epub(&bytes, forced_encoding.as_deref())
        .map_err(|e| anyhow::anyhow!("{}", e))
}

pub fn parse_txt(
    bytes: Vec<u8>,
    forced_encoding: Option<String>,
) -> anyhow::Result<NormalizedBook> {
    validate_legacy_input_size(&bytes, MAX_FILE_SIZE)?;
    crate::book::txt::parse_txt(&bytes, forced_encoding.as_deref())
        .map_err(|e| anyhow::anyhow!("{}", e))
}

pub fn parse_docx(
    bytes: Vec<u8>,
    forced_encoding: Option<String>,
) -> anyhow::Result<NormalizedBook> {
    validate_legacy_input_size(&bytes, MAX_FILE_SIZE)?;
    crate::book::docx::parse_docx(&bytes, forced_encoding.as_deref())
        .map_err(|e| anyhow::anyhow!("{}", e))
}

pub fn parse_rtf(
    bytes: Vec<u8>,
    forced_encoding: Option<String>,
) -> anyhow::Result<NormalizedBook> {
    validate_legacy_input_size(&bytes, MAX_FILE_SIZE)?;
    crate::book::rtf::parse_rtf(&bytes, forced_encoding.as_deref())
        .map_err(|e| anyhow::anyhow!("{}", e))
}

pub fn parse_mobi(
    bytes: Vec<u8>,
    forced_encoding: Option<String>,
) -> anyhow::Result<NormalizedBook> {
    validate_legacy_input_size(&bytes, MAX_FILE_SIZE)?;
    crate::book::mobi::parse_mobi(&bytes, forced_encoding.as_deref())
        .map_err(|e| anyhow::anyhow!("{}", e))
}

/// Parse a CBR/RAR comic from a filesystem path.
///
/// The native UnRAR API is path-based, so unlike the legacy parsers this
/// entry point deliberately does not accept an in-memory byte buffer.
pub fn parse_cbr(path: String) -> anyhow::Result<NormalizedBook> {
    crate::book::cbr::parse_cbr_path(Path::new(&path)).map_err(|e| anyhow::anyhow!("{e}"))
}

/// Write the pages of a CBR into `directory`. Returns page name -> file.
pub fn extract_cbr_pages(
    path: String,
    directory: String,
) -> anyhow::Result<HashMap<String, String>> {
    crate::book::cbr::extract_cbr_pages(Path::new(&path), Path::new(&directory))
}

/// Parse a CBZ (comic book ZIP) from a filesystem path.
pub fn parse_cbz(path: String) -> anyhow::Result<NormalizedBook> {
    crate::book::cbz::parse_cbz_path(Path::new(&path)).map_err(|e| anyhow::anyhow!("{e}"))
}

/// Compute SHA-256 hash of bytes (first `max_bytes` only for efficiency).
pub fn sha256_hash(bytes: Vec<u8>, max_bytes: Option<usize>) -> anyhow::Result<String> {
    let limit = max_bytes.unwrap_or(bytes.len());
    let to_hash = &bytes[..bytes.len().min(limit)];
    Ok(crate::book::sha256_hex(to_hash))
}

/// Quality scoring for Russian/English text decoding.
/// Returns 0.0–1.0 where higher is better. Catches cases where
/// a charset detector confidently returns the wrong encoding.
pub fn score_encoding_quality(text: String) -> f64 {
    if text.is_empty() {
        return 0.0;
    }
    let sample: String = if text.len() > 20000 {
        text.chars().take(20000).collect()
    } else {
        text
    };

    let mut score: f64 = 1.0;

    // Penalize replacement characters (U+FFFD)
    let replacement_count = sample.chars().filter(|&c| c == '\u{FFFD}').count();
    score -= replacement_count as f64 * 0.08;

    // Penalize control characters (except common whitespace: \t \n \r and space)
    let control_count = sample
        .chars()
        .filter(|&c| {
            ('\x00'..='\x08').contains(&c)
                || c == '\x0B'
                || c == '\x0C'
                || ('\x0E'..='\x1F').contains(&c)
        })
        .count();
    score -= control_count as f64 * 0.04;

    // Penalize mojibake patterns (common in wrong-encoding decode).
    // Only Latin chars that appear in double-encoded Cyrillic — Р/С are real
    // Cyrillic letters and must NOT be penalized.
    let chars: Vec<char> = sample.chars().collect();
    let mojibake_count = chars
        .windows(2)
        .filter(|w| matches!(w[0], 'Ð' | 'Ñ' | 'â' | 'Ã'))
        .count();
    score -= mojibake_count as f64 * 0.03;

    // Reward letter density
    let cyrillic_count = sample
        .chars()
        .filter(|c| ('\u{0400}'..='\u{04FF}').contains(c) || *c == 'ё' || *c == 'Ё')
        .count();
    let latin_count = sample.chars().filter(|c| c.is_ascii_alphabetic()).count();
    let letters_count = cyrillic_count + latin_count;
    let char_count = sample.chars().count() as f64;
    if (letters_count as f64) < (char_count * 0.20) {
        score -= 0.25;
    }

    // Reward whitespace density (normal text has spaces/newlines)
    let whitespace_count = sample.chars().filter(|c| c.is_whitespace()).count();
    if (whitespace_count as f64) < (char_count * 0.05) {
        score -= 0.15;
    }

    // Reward common Russian words (simple contains with word-boundary heuristic)
    let lower = sample.to_lowercase();
    let common_words = [
        "и",
        "в",
        "не",
        "на",
        "что",
        "он",
        "она",
        "как",
        "это",
        "его",
        "книга",
        "глава",
    ];
    let common_hits = common_words
        .iter()
        .filter(|word| {
            // Check if word appears as a whole word (surrounded by non-alphanumeric or at boundaries)
            if let Some(pos) = lower.find(*word) {
                let before_ok = pos == 0 || !lower.as_bytes()[pos - 1].is_ascii_alphanumeric();
                let after_pos = pos + word.len();
                let after_ok = after_pos >= lower.len()
                    || !lower.as_bytes()[after_pos].is_ascii_alphanumeric();
                before_ok && after_ok
            } else {
                false
            }
        })
        .count();
    score += common_hits as f64 * 0.02;

    score.clamp(0.0, 1.0)
}

/// Legacy dispatcher — kept for backward compat.
pub fn parse_book_legacy(
    bytes: Vec<u8>,
    format: String,
    forced_encoding: Option<String>,
) -> anyhow::Result<NormalizedBook> {
    let mut book = match format.as_str() {
        "fb2" => parse_fb2(bytes, forced_encoding),
        "epub" => parse_epub(bytes, forced_encoding),
        "txt" => parse_txt(bytes, forced_encoding),
        "docx" => parse_docx(bytes, forced_encoding),
        "rtf" => parse_rtf(bytes, forced_encoding),
        "mobi" | "azw3" | "prc" => parse_mobi(bytes, forced_encoding),
        _ => anyhow::bail!("Unsupported format: {}", format),
    }?;
    crate::book::postprocess_chapters(&mut book.chapters);
    fill_metadata_json(&mut book);
    Ok(book)
}

#[cfg(test)]
mod cover_data_uri_tests {
    use super::validate_legacy_input_size;

    #[test]
    fn rejects_oversized_legacy_input_before_parsing() {
        let error = validate_legacy_input_size(&[0, 1], 1).unwrap_err();

        assert!(error.to_string().contains("Book data exceeds"));
    }
}

#[cfg(test)]
mod document_open_smoke_tests {
    use super::{djvu_page_count, render_djvu_thumbnail};

    // A minimal single-page document. Keeping this local makes the path-API
    // smoke test independent from parser integration fixtures.
    const MINIMAL_DJVU: &[u8] = &[
        0x41, 0x54, 0x26, 0x54, 0x46, 0x4f, 0x52, 0x4d, 0x00, 0x00, 0x00, 0x20, 0x44, 0x4a, 0x56,
        0x55, 0x49, 0x4e, 0x46, 0x4f, 0x00, 0x00, 0x00, 0x0a, 0x00, 0x02, 0x00, 0x02, 0x18, 0x00,
        0x2c, 0x01, 0x16, 0x01, 0x53, 0x6a, 0x62, 0x7a, 0x00, 0x00, 0x00, 0x02, 0xab, 0x7f,
    ];

    fn malformed_djvu_path() -> std::path::PathBuf {
        let path = std::env::temp_dir().join(format!(
            "glibusta-malformed-djvu-{}.djvu",
            uuid::Uuid::new_v4()
        ));
        std::fs::write(&path, b"this is not a DjVu document")
            .expect("write malformed DjVu fixture");
        path
    }

    fn missing_djvu_path() -> String {
        std::env::temp_dir()
            .join(format!(
                "glibusta-missing-djvu-{}.djvu",
                uuid::Uuid::new_v4()
            ))
            .to_string_lossy()
            .into_owned()
    }

    #[test]
    fn malformed_and_missing_djvu_are_reported() {
        let path = malformed_djvu_path();
        let malformed = path.to_string_lossy().into_owned();
        for path in [malformed, missing_djvu_path()] {
            assert!(djvu_page_count(path.clone()).is_err());
            assert!(render_djvu_thumbnail(path, 0, 1080).is_err());
        }
        std::fs::remove_file(path).unwrap();
    }

    #[test]
    fn djvu_path_api_accepts_a_cyrillic_filename() {
        let path =
            std::env::temp_dir().join(format!("glibusta-книга-{}.djvu", uuid::Uuid::new_v4()));
        std::fs::write(&path, MINIMAL_DJVU).expect("write DjVu fixture with a Cyrillic name");

        let page_count = djvu_page_count(path.to_string_lossy().into_owned());

        let _ = std::fs::remove_file(path);
        assert_eq!(
            page_count.expect("Cyrillic path must reach the DjVu parser"),
            1
        );
    }
}

#[cfg(test)]
mod parse_api_tests {
    use super::{
        MAX_FILE_SIZE, apply_txt_filename_author, parse_book, parse_book_legacy,
        read_archive_asset, repair_normalized_book,
    };
    use crate::api::models::{BlockType, TocEntry};
    use std::io::{Cursor, Write};
    use std::path::Path;

    #[test]
    fn path_and_legacy_txt_parsers_return_the_same_book() {
        let bytes = b"A test book\n\nChapter 1\n\nText of the chapter.".to_vec();
        let path = std::env::temp_dir().join(format!(
            "glibusta-parser-parity-{}.txt",
            uuid::Uuid::new_v4()
        ));
        std::fs::write(&path, &bytes).expect("write temporary TXT file");

        let result = (|| {
            let path_book = parse_book(path.to_string_lossy().into_owned())?;
            let legacy_book = parse_book_legacy(bytes, "txt".to_owned(), None)?;
            anyhow::Result::<_>::Ok((path_book, legacy_book))
        })();
        let _ = std::fs::remove_file(&path);

        let (path_book, legacy_book) = result.expect("parse temporary TXT file");
        assert_eq!(
            serde_json::to_value(path_book).expect("serialize path book"),
            serde_json::to_value(legacy_book).expect("serialize legacy book"),
        );
    }

    #[test]
    fn nested_path_rtf_parser_preserves_the_same_bytes_as_legacy_import() {
        let bytes = br"{\rtf1\ansi First paragraph.\par Second paragraph.\par}".to_vec();
        let directory = std::env::temp_dir().join(format!(
            "glibusta-rtf-subdirectory-{}",
            uuid::Uuid::new_v4()
        ));
        let path = directory.join("nested").join("book.rtf");
        std::fs::create_dir_all(path.parent().expect("nested RTF parent"))
            .expect("create nested RTF directory");
        std::fs::write(&path, &bytes).expect("write nested RTF fixture");

        let result = (|| {
            let path_book = parse_book(path.to_string_lossy().into_owned())?;
            let legacy_book = parse_book_legacy(bytes, "rtf".to_owned(), None)?;
            anyhow::Result::<_>::Ok((path_book, legacy_book))
        })();
        let _ = std::fs::remove_dir_all(directory);

        let (path_book, legacy_book) = result.expect("parse nested RTF through both APIs");
        assert_eq!(
            serde_json::to_value(path_book).expect("serialize path book"),
            serde_json::to_value(legacy_book).expect("serialize legacy book"),
        );
    }

    #[test]
    fn txt_path_import_uses_author_from_filename_without_replacing_book_title() {
        let path = std::env::temp_dir().join(format!(
            "Тестовый Автор - filename-metadata-{}.txt",
            uuid::Uuid::new_v4()
        ));
        std::fs::write(&path, "Declared title\n\nBook content.").expect("write temporary TXT file");

        let result = parse_book(path.to_string_lossy().into_owned());
        let _ = std::fs::remove_file(&path);
        let book = result.expect("parse temporary TXT file");

        assert_eq!(book.title, "Declared title");
        assert_eq!(book.authors, ["Тестовый Автор"]);
    }

    #[test]
    fn txt_filename_author_does_not_replace_declared_metadata() {
        let mut book = parse_book_legacy(
            b"Declared title\n\nBook content.".to_vec(),
            "txt".to_owned(),
            None,
        )
        .expect("parse TXT fixture");
        book.authors = vec!["Declared author".to_string()];

        apply_txt_filename_author(&mut book, Path::new("Filename author - filename title.txt"));

        assert_eq!(book.authors, ["Declared author"]);
    }

    #[test]
    fn path_parser_rejects_oversized_file_before_mapping() {
        let path = std::env::temp_dir().join(format!(
            "glibusta-parser-oversize-{}.txt",
            uuid::Uuid::new_v4()
        ));
        std::fs::File::create(&path)
            .and_then(|file| file.set_len(MAX_FILE_SIZE + 1))
            .expect("create oversized sparse TXT file");

        let error = parse_book(path.to_string_lossy().into_owned())
            .expect_err("oversized file must be rejected before mapping");
        let _ = std::fs::remove_file(&path);

        assert!(
            error
                .to_string()
                .contains("File exceeds maximum supported size")
        );
    }

    #[test]
    fn repair_keeps_chapter_with_renderable_image_only() {
        let mut book = parse_book_legacy(b"Book title".to_vec(), "txt".to_owned(), None)
            .expect("parse fixture book");
        let chapter = &mut book.chapters[0];
        chapter.index = 7;
        chapter.blocks[0].text.clear();
        chapter.blocks[0].block_type = BlockType::Image;
        chapter.blocks[0].image_url = Some("images/cover.jpg".to_string());
        book.toc = vec![TocEntry {
            title: "Illustration".to_string(),
            chapter_index: 7,
            children: Vec::new(),
        }];

        let repaired = repair_normalized_book(book);

        assert_eq!(repaired.chapters.len(), 1);
        assert_eq!(repaired.chapters[0].index, 0);
        assert_eq!(repaired.toc[0].chapter_index, 0);
    }

    #[test]
    fn repair_removes_invalid_nested_toc_entries() {
        let mut book = parse_book_legacy(b"Book title".to_vec(), "txt".to_owned(), None)
            .expect("parse fixture book");
        book.toc = vec![TocEntry {
            title: "Chapter".to_string(),
            chapter_index: 0,
            children: vec![TocEntry {
                title: "Missing section".to_string(),
                chapter_index: 99,
                children: Vec::new(),
            }],
        }];

        let repaired = repair_normalized_book(book);

        assert!(repaired.toc[0].children.is_empty());
    }

    #[test]
    fn asset_lookup_matches_the_entry_basename_not_an_arbitrary_suffix() {
        let mut bytes = Cursor::new(Vec::new());
        let mut writer = zip::ZipWriter::new(&mut bytes);
        let options = zip::write::FileOptions::<()>::default()
            .compression_method(zip::CompressionMethod::Stored);
        writer
            .start_file("word/media/notimage1.png", options)
            .expect("start colliding asset");
        writer.write_all(b"wrong").expect("write colliding asset");
        writer
            .start_file("word/media/image1.png", options)
            .expect("start requested asset");
        writer.write_all(b"correct").expect("write requested asset");
        writer.finish().expect("finish archive");

        let archive_bytes = bytes.into_inner();
        let mut archive = crate::book::archive::decode_zip(&archive_bytes).expect("open archive");

        assert_eq!(
            read_archive_asset(&mut archive, "image1.png").expect("load requested asset"),
            b"correct",
        );
    }
}
