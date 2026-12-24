/* Identify the boot filesystem without mounting candidates or replaying a journal. */
#include <fcntl.h>
#include <string.h>
#include <unistd.h>

int main(int argc, char **argv)
{
    static const char label[16] = "DS213J-BOOT";
    unsigned char superblock[136];
    if (argc != 2)
        return 2;
    int fd = open(argv[1], O_RDONLY);
    if (fd < 0 || pread(fd, superblock, sizeof(superblock), 1024) != sizeof(superblock))
        return 1;
#ifdef BOOT_UUID_BYTES
    static const unsigned char uuid[16] = BOOT_UUID_BYTES;
    if (memcmp(superblock + 104, uuid, sizeof(uuid)) != 0)
        return 1;
#endif
    return !(superblock[56] == 0x53 && superblock[57] == 0xef &&
             memcmp(superblock + 120, label, sizeof(label)) == 0);
}
