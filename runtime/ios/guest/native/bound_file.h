#ifndef DSH_IOS_BOUND_FILE_H
#define DSH_IOS_BOUND_FILE_H
#include <stdbool.h>
#include <stddef.h>
#include <sys/stat.h>
#include <sys/statvfs.h>
#include <sys/types.h>
#include <time.h>
typedef struct kh_root kh_root;
typedef struct kh_file kh_file;
kh_root *kh_root_new(int trusted_root_fd, bool readonly);
// Workspace/temp policy: reject multi-link ordinary files and guest hardlink
// creation. Trusted immutable image roots may use the original constructor
// after manifest validation.
kh_root *kh_root_new_workspace(int trusted_root_fd, bool readonly);
void kh_root_free(kh_root *root);
kh_file *kh_file_open(kh_root *, const char *, size_t, int flags, mode_t);
bool kh_file_readonly(const kh_file *);
void kh_file_close(kh_file *);
kh_file *kh_file_dup(kh_file *);
ssize_t kh_file_read(kh_file *, void *, size_t);
ssize_t kh_file_pread(kh_file *, void *, size_t, off_t);
ssize_t kh_file_write(kh_file *, const void *, size_t);
ssize_t kh_file_pwrite(kh_file *, const void *, size_t, off_t);
off_t kh_file_seek(kh_file *, off_t, int);
int kh_file_stat(kh_file *, struct stat *);
int kh_file_truncate(kh_file *, off_t);
int kh_file_chmod(kh_file *, mode_t);
int kh_file_chown(kh_file *, uid_t, gid_t);
int kh_file_times(kh_file *, const struct timespec[2]);
int kh_file_sync(kh_file *);
void *kh_file_map_private(kh_file *, size_t, int prot, int flags, off_t);
int kh_file_rename(kh_root *, const char *, size_t, kh_root *, const char *,
                    size_t);
int kh_file_link(kh_root *, const char *, size_t, kh_root *, const char *,
                  size_t);
// Creates relative link text with no .. component at a bound destination.
// Existing destinations are never replaced; later resolution belongs to guest
// VFS (pre-existing links/rename can change its target).
int kh_file_symlink(kh_root *, const char *target, size_t target_length,
                     const char *link, size_t link_length);
int kh_file_unlink(kh_root *, const char *, size_t);
typedef struct kh_directory kh_directory;
// Empty relative path denotes this capability root; other paths use
// bound_parent.
kh_directory *kh_directory_open(kh_root *, const char *, size_t);
void kh_directory_close(kh_directory *);
// 1 entry, 0 EOF, -1 error; copies name (never returns host dirent storage).
int kh_directory_next(kh_directory *, char *, size_t, ino_t *);
int kh_directory_rewind(kh_directory *);
long kh_directory_tell(kh_directory *);
void kh_directory_seek(kh_directory *, long);
int kh_directory_stat(kh_directory *, struct stat *);
int kh_directory_chmod(kh_directory *, mode_t);
int kh_directory_times(kh_directory *, const struct timespec[2]);
int kh_directory_make(kh_root *, const char *, size_t, mode_t);
int kh_directory_remove(kh_root *, const char *, size_t);
// lstat-style leaf only; never follows a host symlink.
int kh_root_lstat(kh_root *, const char *, size_t, struct stat *);
ssize_t kh_root_readlink(kh_root *, const char *, size_t, char *, size_t);
bool kh_root_readonly(kh_root *);
int kh_root_statvfs(kh_root *, struct statvfs *);
int kh_file_relative_path(kh_root *, kh_file *, char *, size_t);
int kh_directory_relative_path(kh_root *, kh_directory *, char *, size_t);
#endif
