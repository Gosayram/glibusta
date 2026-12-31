use anyhow::{Result, bail};

use super::BinaryReader;

pub(crate) struct MobiHeader {
    pub compression: u16,
    pub encryption_type: u16,
    pub text_length: u32,
    pub text_encoding: u32,
    pub text_record_count: u16,
    #[allow(dead_code)]
    pub record_size: u16,
    pub full_name_offset: u32,
    pub full_name_length: u32,
    /// MOBI's Windows-LCID-like book locale. This is deliberately kept raw:
    /// the MOBI reference describes its byte layout but does not define a
    /// complete mapping to BCP-47.
    pub locale: Option<u32>,
    /// Dictionary source locale, when the variable-length header contains it.
    pub input_language: Option<u32>,
    /// Dictionary target locale, when the variable-length header contains it.
    pub output_language: Option<u32>,
    pub exth_flags: u32,
    pub first_image_record_index: u32,
    pub extra_data_flags: u32,
    /// KF8 only: the record with the borders of the text and of its style sheets.
    pub fdst_record_index: Option<u32>,
}

pub(crate) struct MobiHeaderParser;

impl MobiHeaderParser {
    const MOBI_OFFSET: usize = 16;
    const MIN_HEADER_LENGTH: usize = 16;
    const FULL_NAME_END: usize = 76;
    const LOCALE_END: usize = 80;
    const INPUT_LANGUAGE_END: usize = 84;
    const OUTPUT_LANGUAGE_END: usize = 88;
    const FIRST_IMAGE_RECORD_END: usize = 96;
    const EXTH_FLAGS_END: usize = 116;
    const FDST_COUNT_END: usize = 184;
    const EXTRA_DATA_FLAGS_END: usize = 228;

    pub fn parse(&self, record0: &[u8]) -> Result<MobiHeader> {
        let reader = BinaryReader::new(record0);
        let mobi_offset = Self::MOBI_OFFSET;

        if reader.ascii(mobi_offset, 4)? != "MOBI" {
            bail!("Invalid MOBI header");
        }

        let header_length = reader.u32be(mobi_offset + 4)? as usize;
        let Some(header_end) = mobi_offset.checked_add(header_length) else {
            bail!("MOBI header length overflows record 0");
        };
        if header_length < Self::MIN_HEADER_LENGTH || header_end > record0.len() {
            bail!("MOBI header length exceeds record 0");
        }

        // Fields introduced after the original MOBI header are optional.  Do
        // not reinterpret trailing record data as header fields when an older
        // variable-length header ends before them.
        let (full_name_offset, full_name_length) = if header_length >= Self::FULL_NAME_END {
            (
                reader.u32be(mobi_offset + 68)?,
                reader.u32be(mobi_offset + 72)?,
            )
        } else {
            (0, 0)
        };
        let locale = (header_length >= Self::LOCALE_END)
            .then(|| reader.u32be(mobi_offset + 76))
            .transpose()?;
        let input_language = (header_length >= Self::INPUT_LANGUAGE_END)
            .then(|| reader.u32be(mobi_offset + 80))
            .transpose()?;
        let output_language = (header_length >= Self::OUTPUT_LANGUAGE_END)
            .then(|| reader.u32be(mobi_offset + 84))
            .transpose()?;
        let first_image_record_index = if header_length >= Self::FIRST_IMAGE_RECORD_END {
            reader.u32be(mobi_offset + 92)?
        } else {
            0
        };
        let exth_flags = if header_length >= Self::EXTH_FLAGS_END {
            reader.u32be(mobi_offset + 112)?
        } else {
            0
        };
        let extra_data_flags = if header_length >= Self::EXTRA_DATA_FLAGS_END {
            reader.u32be(mobi_offset + 224)?
        } else {
            0
        };

        // Older versions keep other numbers in these fields.
        let fdst_record_index = (header_length >= Self::FDST_COUNT_END
            && reader.u32be(mobi_offset + 20)? >= 8
            && reader.u32be(mobi_offset + 180)? > 1)
            .then(|| reader.u32be(mobi_offset + 176))
            .transpose()?;

        Ok(MobiHeader {
            compression: reader.u16be(0)?,
            encryption_type: reader.u16be(12)?,
            text_length: reader.u32be(4)?,
            text_encoding: reader.u32be(mobi_offset + 12)?,
            text_record_count: reader.u16be(8)?,
            record_size: reader.u16be(10)?,
            full_name_offset,
            full_name_length,
            locale,
            input_language,
            output_language,
            exth_flags,
            first_image_record_index,
            extra_data_flags,
            fdst_record_index,
        })
    }
}
