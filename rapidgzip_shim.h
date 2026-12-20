#ifndef RAPIDGZIP_MOJO_H
#define RAPIDGZIP_MOJO_H
#ifdef __cplusplus
extern "C" {
#endif

/* Targets use LP64. The reader borrows bytes until close. Serialize calls on
 * each handle and close once. NULL path selects memory. workers=0 means auto.
 * Every operation returns 0 on success, -1 on failure. Error text lasts
 * until the next failure on the same thread. */
const char *rg_error(void);
int rg_open(void **out, const char *path, const unsigned char *data,
            unsigned long length, unsigned int workers, unsigned long chunk,
            int verify, int keep_index, int use_pread);
void rg_close(void *reader);
int rg_read(void *reader, unsigned char *dst, unsigned long capacity, unsigned long *count);
int rg_skip(void *reader, unsigned long amount, unsigned long *count);
int rg_write_fd(void *reader, int fd, unsigned long amount, unsigned long *count);
int rg_seek(void *reader, long offset, int origin, unsigned long *position);
int rg_tell(void *reader, unsigned long *position);
int rg_build_index(void *reader);
int rg_import_index(void *reader, const char *path);
int rg_export_index(void *reader, const char *path);
/* Returns -1 if capacity is insufficient, including when exactly capacity
 * bytes were produced but the stream still has more data. */
int rg_decompress(const unsigned char *data, unsigned long length, unsigned char *dst,
                  unsigned long capacity, unsigned long *count, unsigned int workers);
#ifdef __cplusplus
}
#endif
#endif
