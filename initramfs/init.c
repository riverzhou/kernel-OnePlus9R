// SPDX-License-Identifier: GPL-2.0-only
/*
 * OnePlus 9R (lemonades) minimal first-stage init.
 *
 * Static C replacement for the previous BusyBox + bringup-init shell script.
 * The kernel starts this as PID 1 from the initramfs.  It mounts the pseudo
 * filesystems, mounts the ext4 root (UFS userdata, /dev/sda14) at /sysroot,
 * moves dev/proc/sys/run into it, chroots and execs systemd.  It never writes
 * to a block device and never waits for USB or network.
 *
 * The first-stage scheme follows the Y700 tree's kernel/initramfs/init.c.
 * Device name and mount options are the 9R values from
 * initramfs/bringup-init and docs/status.md, not copied from another device.
 */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdarg.h>
#include <stdio.h>
#include <string.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <unistd.h>

#define NEWROOT		"/sysroot"
#define ROOT_DEV	"/dev/sda14"
#define SYSTEMD		"/usr/lib/systemd/systemd"

/* Diagnostic output must keep working before and after switch_root. */
static void write_all(int fd, const char *buf, size_t len)
{
	while (len > 0) {
		ssize_t n = write(fd, buf, len);

		if (n < 0) {
			if (errno == EINTR)
				continue;
			break;
		}
		if (n == 0)
			break;
		buf += n;
		len -= (size_t)n;
	}
}

static void write_to(const char *path, const char *text)
{
	int fd = open(path, O_WRONLY | O_CLOEXEC);

	if (fd < 0)
		return;
	write_all(fd, text, strlen(text));
	close(fd);
}

/*
 * Same two destinations as the old shell log(): kernel log (level-prefixed)
 * and tty0 (plain) so boot progress is visible on the internal display.
 */
static void boot_log(int priority, const char *fmt, ...)
{
	char msg[448];
	char line[512];
	va_list ap;
	int n;

	va_start(ap, fmt);
	vsnprintf(msg, sizeof(msg), fmt, ap);
	va_end(ap);

	n = snprintf(line, sizeof(line), "<%d>LEMONADES-BOOT: %s", priority,
		     msg);
	if (n > 0 && (size_t)n < sizeof(line))
		write_to("/dev/kmsg", line);

	n = snprintf(line, sizeof(line), "LEMONADES-BOOT: %s", msg);
	if (n > 0 && (size_t)n < sizeof(line))
		write_to("/dev/tty0", line);
}

static int make_dir(const char *path)
{
	if (mkdir(path, 0755) == 0 || errno == EEXIST)
		return 0;

	boot_log(3, "mkdir %s failed: %s\n", path, strerror(errno));
	return -1;
}

static int mount_pseudo(void)
{
	/* devtmpfs first so boot_log() can use /dev/kmsg on later failures. */
	if (make_dir("/dev"))
		return -1;
	if (mount("devtmpfs", "/dev", "devtmpfs", 0, NULL) &&
	    errno != EBUSY)
		return -1;

	if (make_dir("/proc") || make_dir("/sys") || make_dir("/run") ||
	    make_dir("/tmp") || make_dir(NEWROOT))
		return -1;

	if (mount("proc", "/proc", "proc", 0, NULL) && errno != EBUSY) {
		boot_log(3, "mount proc failed: %s\n", strerror(errno));
		return -1;
	}
	if (mount("sysfs", "/sys", "sysfs", 0, NULL) && errno != EBUSY) {
		boot_log(3, "mount sysfs failed: %s\n", strerror(errno));
		return -1;
	}
	if (mount("tmpfs", "/run", "tmpfs", 0, "mode=755") && errno != EBUSY) {
		boot_log(3, "mount tmpfs /run failed: %s\n", strerror(errno));
		return -1;
	}

	/* Preserve what the BusyBox init also did.  The kernel/systemd can
	 * still mount devpts itself if this optional step fails. */
	if (make_dir("/dev/pts"))
		return -1;
	if (mount("devpts", "/dev/pts", "devpts", 0, NULL) &&
	    errno != EBUSY)
		boot_log(4, "mount devpts failed: %s (continuing)\n",
			 strerror(errno));

	return 0;
}

static const char *find_root(void)
{
	struct stat st;

	if (stat(ROOT_DEV, &st) == 0 && S_ISBLK(st.st_mode))
		return ROOT_DEV;
	return NULL;
}

static int move_tree(const char *src, const char *dst)
{
	char path[128];

	snprintf(path, sizeof(path), "%s%s", NEWROOT, dst);
	if (make_dir(path))
		return -1;
	if (mount(src, path, NULL, MS_MOVE, NULL)) {
		boot_log(3, "move %s to %s failed: %s\n", src, path,
			 strerror(errno));
		return -1;
	}
	return 0;
}

static void die(const char *what)
{
	boot_log(3, "%s; staying in initramfs\n", what);
	for (;;)
		sleep(3600);
}

int main(void)
{
	const char *dev;
	char *const argv[] = { SYSTEMD, NULL };
	char *const envp[] = {
		"HOME=/",
		"TERM=linux",
		"PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin",
		NULL,
	};

	if (mount_pseudo())
		die("could not mount pseudo filesystems");

	for (;;) {
		int tries = 0;

		while (!(dev = find_root()) && tries++ < 100)
			usleep(100000);
		if (!dev) {
			boot_log(4, "root device %s not found; retrying\n",
				 ROOT_DEV);
			sleep(1);
			continue;
		}

		boot_log(6, "mounting %s on %s\n", dev, NEWROOT);
		if (mount(dev, NEWROOT, "ext4", MS_NOATIME, NULL)) {
			boot_log(3, "mount %s failed: %s; retrying\n", dev,
				 strerror(errno));
			sleep(2);
			continue;
		}
		if (access(NEWROOT SYSTEMD, X_OK)) {
			boot_log(3, "%s has no executable %s; retrying\n",
				 dev, SYSTEMD);
			umount(NEWROOT);
			sleep(2);
			continue;
		}
		break;
	}

	if (move_tree("/dev", "/dev") || move_tree("/proc", "/proc") ||
	    move_tree("/sys", "/sys") || move_tree("/run", "/run"))
		die("could not move pseudo filesystems into the new root");

	if (chdir(NEWROOT) || mount(".", "/", NULL, MS_MOVE, NULL) ||
	    chroot(".") || chdir("/"))
		die("switch_root failed");

	boot_log(6, "switching to systemd\n");
	execve(argv[0], argv, envp);

	boot_log(3, "exec %s failed: %s\n", SYSTEMD, strerror(errno));
	for (;;)
		sleep(3600);
}
