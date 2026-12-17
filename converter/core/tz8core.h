// tz8core: converts the .TZR raw files written by the Panasonic Lumix DMC-TZ8 (experimental RAW firmware) to DNG.
// This product includes DNG technology under license by Adobe.
#ifndef TZ8CORE_H
#define TZ8CORE_H

#define TZ8_VERSION "2.1"

#ifdef __cplusplus
extern "C" {
#endif

// Results
#define TZ8_OK       0   // converted, metadata copied, no warnings
#define TZ8_WARNING  1   // converted, with warnings (see the report)
#define TZ8_ERROR    2   // not converted: no DNG written
#define TZ8_NO_JPEG  3   // JPEG problem (missing, unreadable or from another camera): DNG written without metadata

// Flags
#define TZ8_REPAIR   1   // put shifted columns back in place, rebuild missing rows and defective pixels
#define TZ8_LOSSLESS 2   // lossless JPEG compression (DNG Compression = 7) instead of uncompressed

// tzr: the .TZR file. jpg: JPEG to copy the metadata from (NULL = the one with the same name). dng: file to write.
// report: text, one line per item, separated by \n; warnings start with "WARNING: ", errors with "ERROR: ".
// File names are UTF-8 on every system. Safe to call from several threads at once.
int tz8_convert(const char *tzr, const char *jpg, const char *dng, int flags, char *report, int report_len);
const char *tz8_version(void);

#ifdef __cplusplus
}
#endif
#endif
