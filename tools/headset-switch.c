/*
 * headset-switch: a uinput device that only advertises headset switches
 * (SW_HEADPHONE_INSERT, SW_MICROPHONE_INSERT), all permanently "unplugged".
 *
 * The Pixel 6a has no headphone jack, so no input device reports EV_SW.
 * pulseaudio-modules-droid 14.2.109 then fails "input device detection" and
 * aborts in its error path (mainloop_io_free(NULL); fixed upstream in
 * mer-hybris/pulseaudio-modules-droid dfda983 "extevdev: Fix startup crash
 * when no input device is found"). Giving it one switch device avoids the
 * crash. Drop this once the rootfs ships the fix.
 *
 * Build: aarch64-linux-gnu-gcc -static -O2 -o headset-switch headset-switch.c
 */
#include <fcntl.h>
#include <linux/uinput.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>

int main(void)
{
	struct uinput_setup us;
	int fd = open("/dev/uinput", O_WRONLY | O_CLOEXEC);

	if (fd < 0) {
		perror("open /dev/uinput");
		return 1;
	}
	if (ioctl(fd, UI_SET_EVBIT, EV_SW) < 0 ||
	    ioctl(fd, UI_SET_SWBIT, SW_HEADPHONE_INSERT) < 0 ||
	    ioctl(fd, UI_SET_SWBIT, SW_MICROPHONE_INSERT) < 0) {
		perror("UI_SET_*BIT");
		return 1;
	}
	memset(&us, 0, sizeof(us));
	us.id.bustype = BUS_VIRTUAL;
	strcpy(us.name, "bluejay-headset-switch");
	if (ioctl(fd, UI_DEV_SETUP, &us) < 0 || ioctl(fd, UI_DEV_CREATE) < 0) {
		perror("UI_DEV_SETUP/CREATE");
		return 1;
	}
	/* The device lives as long as this fd; switches stay at 0. */
	for (;;)
		pause();
}
