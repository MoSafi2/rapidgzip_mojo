#include "rapidgzip_shim.h"
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>

int main(int argc, char **argv) {
    assert(argc >= 4 && sizeof(unsigned long) == 8 && sizeof(void *) == 8);
    void *h = NULL;
    unsigned long count = 0, pos = 0;
    unsigned char buf[262144];
    assert(rg_read(NULL, buf, sizeof(buf), &count) == -1 && *rg_error());
    assert(rg_open(&h, argv[1], NULL, 0, atoi(argv[3]), 4194304, 1, 1, 1) == 0);
    assert(rg_tell(h, &pos) == 0 && pos == 0);
    assert(rg_seek(h, 0, 0, &pos) == 0 && pos == 0);
    int status;
    do {
        status = rg_read(h, buf, sizeof(buf), &count);
        if (!status) assert(fwrite(buf, 1, count, stdout) == count);
    } while (!status && count);
    rg_close(h);
    if (status) fprintf(stderr, "%s\n", rg_error());
    return status != 0;
}
