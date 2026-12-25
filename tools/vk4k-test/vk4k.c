/*
 * vk4k-test - a small Vulkan 1.3 3D fullscreen test for the OnePlus 9R.
 *
 * Uses dynamic rendering, synchronization2, timeline semaphores, push
 * constants, a depth attachment and a fullscreen swapchain.  Run it on the
 * external monitor with the X11 DISPLAY so the fullscreen window is placed
 * on the 3840x2160 output.
 *
 * SPDX-License-Identifier: MIT
 */
#ifndef _GNU_SOURCE
#define _GNU_SOURCE
#endif
#include <SDL2/SDL.h>
#include <SDL2/SDL_vulkan.h>
#include <vulkan/vulkan.h>

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

extern unsigned char cube_vert_spv[];
extern unsigned int cube_vert_spv_len;
extern unsigned char cube_frag_spv[];
extern unsigned int cube_frag_spv_len;

#define MAX_INSTANCES 256

typedef struct {
	SDL_Window *window;
	VkInstance instance;
	VkPhysicalDevice phys;
	VkPhysicalDeviceProperties props;
	VkDevice dev;
	VkQueue queue;
	uint32_t queue_family;
	VkSurfaceKHR surface;
	VkFormat format;
	VkColorSpaceKHR color_space;
	VkExtent2D extent;
	VkPresentModeKHR present_mode;
	VkBool32 has_mailbox;
	VkBool32 has_immediate;
	VkSwapchainKHR swapchain;
	uint32_t image_count;
	VkImage *images;
	VkImageView *views;
	VkImage depth_image;
	VkDeviceMemory depth_mem;
	VkImageView depth_view;
	VkPipelineLayout layout;
	VkPipeline pipeline;
	VkPipeline hud_pipeline;
	uint32_t scene_count;
	VkShaderModule vert_mod;
	VkShaderModule frag_mod;
	VkCommandPool pool;
	VkCommandBuffer cmd;
	VkSemaphore img_avail;
	VkSemaphore render_done;
	VkSemaphore timeline;
	VkBuffer vb;
	VkDeviceMemory vb_mem;
	VkBuffer inst_buf;
	VkDeviceMemory inst_mem;
	void *inst_map;
	uint32_t inst_count;
} App;

static void die_vk(VkResult r, const char *what)
{
	fprintf(stderr, "Vulkan error %d (%d) at %s\n", (int)r, (int)r, what);
	exit(1);
}

#define VK_CHK(x) do { VkResult _r = (x); if (_r != VK_SUCCESS) die_vk(_r, #x); } while (0)

static uint32_t find_mem(App *a, uint32_t bits, VkMemoryPropertyFlags props)
{
	VkPhysicalDeviceMemoryProperties mp;
	vkGetPhysicalDeviceMemoryProperties(a->phys, &mp);
	for (uint32_t i = 0; i < mp.memoryTypeCount; i++) {
		if ((bits & (1u << i)) &&
		    (mp.memoryTypes[i].propertyFlags & props) == props)
			return i;
	}
	fprintf(stderr, "no suitable Vulkan memory type (bits=%x props=%x)\n", bits, props);
	exit(1);
}

/* Column-major 4x4 matrices. */
static void mat4_mul(float *o, const float *a, const float *b)
{
	float t[16];
	for (int c = 0; c < 4; c++)
		for (int r = 0; r < 4; r++) {
			float s = 0;
			for (int k = 0; k < 4; k++)
				s += a[k * 4 + r] * b[c * 4 + k];
			t[c * 4 + r] = s;
		}
	memcpy(o, t, sizeof(t));
}

static void mat4_identity(float *m)
{
	memset(m, 0, 16 * sizeof(float));
	m[0] = m[5] = m[10] = m[15] = 1.0f;
}

static void mat4_translate(float *m, float x, float y, float z)
{
	mat4_identity(m);
	m[12] = x; m[13] = y; m[14] = z;
}

static void mat4_scale(float *m, float x, float y, float z)
{
	mat4_identity(m);
	m[0] = x; m[5] = y; m[10] = z;
}

static void mat4_rot_x(float *m, float a)
{
	float c = cosf(a), s = sinf(a);
	float r[16] = {1,0,0,0, 0,c,s,0, 0,-s,c,0, 0,0,0,1};
	memcpy(m, r, sizeof(r));
}

static void mat4_rot_y(float *m, float a)
{
	float c = cosf(a), s = sinf(a);
	float r[16] = {c,0,-s,0, 0,1,0,0, s,0,c,0, 0,0,0,1};
	memcpy(m, r, sizeof(r));
}

static void mat4_rot_z(float *m, float a)
{
	float c = cosf(a), s = sinf(a);
	float r[16] = {c,s,0,0, -s,c,0,0, 0,0,1,0, 0,0,0,1};
	memcpy(m, r, sizeof(r));
}

static void mat4_model(float *out, float tx, float ty, float tz,
		       float sx, float sy, float sz,
		       float rx, float ry, float rz)
{
	float t[16], s[16], rx_m[16], ry_m[16], rz_m[16], a[16], b[16], c[16];
	mat4_translate(t, tx, ty, tz);
	mat4_scale(s, sx, sy, sz);
	mat4_rot_x(rx_m, rx);
	mat4_rot_y(ry_m, ry);
	mat4_rot_z(rz_m, rz);
	mat4_mul(a, t, ry_m);
	mat4_mul(b, a, rx_m);
	mat4_mul(c, b, rz_m);
	mat4_mul(out, c, s);
}

static void make_viewproj(float *vp, uint32_t w, uint32_t h)
{
	float proj[16] = {0}, view[16] = {0}, pv[16];
	float f = 1.0f / tanf(0.5f * 45.0f * 3.14159265358979f / 180.0f);
	proj[0] = f / ((float)w / (float)h);
	proj[5] = -f; /* Vulkan NDC Y points down */
	proj[10] = (100.0f + 0.1f) / (0.1f - 100.0f);
	proj[11] = -1.0f;
	proj[14] = (2.0f * 100.0f * 0.1f) / (0.1f - 100.0f);
	view[0] = view[5] = view[10] = view[15] = 1.0f;
	view[13] = 0.35f;
	view[14] = -9.5f;
	mat4_mul(pv, proj, view);
	memcpy(vp, pv, 16 * sizeof(float));
}

/* Cube mesh: position + face normal, 36 non-indexed vertices. */
static void make_cube_mesh(float *v)
{
	static const float p[6][4][3] = {
		{{-1,-1, 1},{ 1,-1, 1},{ 1, 1, 1},{-1, 1, 1}},
		{{ 1,-1,-1},{-1,-1,-1},{-1, 1,-1},{ 1, 1,-1}},
		{{ 1,-1, 1},{ 1,-1,-1},{ 1, 1,-1},{ 1, 1, 1}},
		{{-1,-1,-1},{-1,-1, 1},{-1, 1, 1},{-1, 1,-1}},
		{{-1, 1, 1},{ 1, 1, 1},{ 1, 1,-1},{-1, 1,-1}},
		{{-1,-1,-1},{ 1,-1,-1},{ 1,-1, 1},{-1,-1, 1}},
	};
	static const float n[6][3] = {
		{0,0,1}, {0,0,-1}, {1,0,0}, {-1,0,0}, {0,1,0}, {0,-1,0},
	};
	static const int idx[6] = {0, 1, 2, 0, 2, 3};
	int k = 0;
	for (int f = 0; f < 6; f++) {
		for (int i = 0; i < 6; i++) {
			int q = idx[i];
			memcpy(&v[k * 6], p[f][q], 3 * sizeof(float));
			memcpy(&v[k * 6 + 3], n[f], 3 * sizeof(float));
			k++;
		}
	}
}

static void put_instance(float *d, uint32_t *n, float tx, float ty, float tz,
			 float sx, float sy, float sz,
			 float rx, float ry, float rz,
			 float cr, float cg, float cb)
{
	if (*n >= MAX_INSTANCES) return;
	float *o = d + (*n) * 20;
	mat4_model(o, tx, ty, tz, sx, sy, sz, rx, ry, rz);
	o[16] = cr; o[17] = cg; o[18] = cb; o[19] = 1.0f;
	(*n)++;
}

/* 22 lit objects: a hero cube, two rings of orbiting cubes and a floor slab. */
static void build_scene(App *a, float t)
{
	static const float pal[7][3] = {
		{1.00f, 0.22f, 0.16f}, {0.25f, 0.90f, 0.42f}, {0.25f, 0.52f, 1.00f},
		{1.00f, 0.78f, 0.16f}, {0.86f, 0.29f, 0.95f}, {0.14f, 0.83f, 0.90f},
		{1.00f, 0.50f, 0.20f},
	};
	float *d = (float *)a->inst_map;
	uint32_t n = 0;
	put_instance(d, &n, 0, 0, 0, 1.25f, 1.25f, 1.25f,
		     t * 0.50f, t * 0.80f, t * 0.28f, 1.0f, 0.82f, 0.25f);
	for (int i = 0; i < 12; i++) {
		float ang = i * (6.2831853f / 12.0f) + t * 0.35f;
		float rad = 3.30f + 0.20f * sinf(i * 1.7f);
		float y = (i & 1) ? 1.35f : -1.35f;
		float sc = 0.40f + 0.10f * sinf(i * 1.1f);
		const float *c = pal[i % 7];
		put_instance(d, &n, cosf(ang) * rad, y, sinf(ang) * rad,
			     sc, sc, sc, t * 0.9f + i * 0.7f,
			     t * 0.65f + i * 0.4f, i * 0.9f, c[0], c[1], c[2]);
	}
	for (int i = 0; i < 8; i++) {
		float ang = -t * 0.55f + i * (6.2831853f / 8.0f);
		float sc = 0.24f + 0.05f * sinf(i * 2.0f);
		const float *c = pal[(i + 3) % 7];
		put_instance(d, &n, cosf(ang) * 1.95f, (i & 1) ? 0.62f : -0.62f,
			     sinf(ang) * 1.95f, sc, sc, sc,
			     t * 1.2f + i, t * 0.4f + i * 0.9f, t * 0.3f,
			     c[0], c[1], c[2]);
	}
	put_instance(d, &n, 0, -2.55f, 0, 6.8f, 0.06f, 6.8f,
		     0, 0, 0, 0.07f, 0.13f, 0.20f);
	a->scene_count = n;
	a->inst_count = n;
}


static int seven_seg(char c)
{
	switch (c) {
	case '0': return 0x3F; case '1': return 0x06; case '2': return 0x5B;
	case '3': return 0x4F; case '4': return 0x66; case '5': return 0x6D;
	case '6': return 0x7D; case '7': return 0x07; case '8': return 0x7F;
	case '9': return 0x6F; case 'F': return 0x71; case 'P': return 0x73;
	case 'S': return 0x6D; case 'Y': return 0x6E; case 'N': return 0x37;
	case 'C': return 0x39; case 'O': return 0x3F; case 'V': return 0x3E;
	default: return 0;
	}
}

static void put_hud_char(float *d, uint32_t *n, char c, float x, float y,
			 float w, float h, float r, float g, float b)
{
	int m = seven_seg(c);
	if (!m) return;
	float th = h * 0.16f, tv = w * 0.20f;
	float sxh = w * 0.5f, syh = th * 0.5f;
	float sxv = tv * 0.5f, syv = h * 0.25f;
	if (m & 1) put_instance(d, n, x + w * 0.5f, y + h - th * 0.5f, 0, sxh, syh, 0.02f, 0, 0, 0, r, g, b);
	if (m & 2) put_instance(d, n, x + w - tv * 0.5f, y + h * 0.75f, 0, sxv, syv, 0.02f, 0, 0, 0, r, g, b);
	if (m & 4) put_instance(d, n, x + w - tv * 0.5f, y + h * 0.25f, 0, sxv, syv, 0.02f, 0, 0, 0, r, g, b);
	if (m & 8) put_instance(d, n, x + w * 0.5f, y + th * 0.5f, 0, sxh, syh, 0.02f, 0, 0, 0, r, g, b);
	if (m & 16) put_instance(d, n, x + tv * 0.5f, y + h * 0.25f, 0, sxv, syv, 0.02f, 0, 0, 0, r, g, b);
	if (m & 32) put_instance(d, n, x + tv * 0.5f, y + h * 0.75f, 0, sxv, syv, 0.02f, 0, 0, 0, r, g, b);
	if (m & 64) put_instance(d, n, x + w * 0.5f, y + h * 0.5f, 0, sxh, syh, 0.02f, 0, 0, 0, r, g, b);
}

static void build_hud(App *a, int fps, int vsync_on)
{
	char text[32];
	uint32_t n = a->scene_count;
	float x = -0.95f, y = 0.84f, w = 0.045f, h = 0.095f, step = 0.056f;
	if (fps > 999) fps = 999;
	if (fps < 0) fps = 0;
	snprintf(text, sizeof(text), "FPS %3d  V %s", fps, vsync_on ? "ON" : "OFF");
	for (int i = 0; text[i]; i++) {
		float cr = vsync_on ? 0.82f : 1.0f;
		float cg = vsync_on ? 1.0f : 0.64f;
		float cb = vsync_on ? 0.84f : 0.72f;
		put_hud_char((float *)a->inst_map, &n, text[i], x, y, w, h, cr, cg, cb);
		x += step;
	}
	a->inst_count = n;
}

static void make_buffer(App *a, VkDeviceSize size, VkBufferUsageFlags usage,
			VkMemoryPropertyFlags mem_props, VkBuffer *buf, VkDeviceMemory *mem)
{
	VkBufferCreateInfo bi = {
		.sType = VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO,
		.size = size, .usage = usage, .sharingMode = VK_SHARING_MODE_EXCLUSIVE,
	};
	VK_CHK(vkCreateBuffer(a->dev, &bi, NULL, buf));
	VkMemoryRequirements req;
	vkGetBufferMemoryRequirements(a->dev, *buf, &req);
	VkMemoryAllocateInfo ai = {
		.sType = VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
		.allocationSize = req.size,
		.memoryTypeIndex = find_mem(a, req.memoryTypeBits, mem_props),
	};
	VK_CHK(vkAllocateMemory(a->dev, &ai, NULL, mem));
	VK_CHK(vkBindBufferMemory(a->dev, *buf, *mem, 0));
}

static void create_context(App *a, int window_w, int window_h)
{
	VkApplicationInfo ai = {
		.sType = VK_STRUCTURE_TYPE_APPLICATION_INFO,
		.pApplicationName = "vk4k-test", .applicationVersion = 1,
		.pEngineName = "vk4k-test", .engineVersion = 1,
		.apiVersion = VK_API_VERSION_1_3,
	};
	uint32_t next = 0;
	SDL_Vulkan_GetInstanceExtensions(a->window, &next, NULL);
	const char **exts = calloc(next, sizeof(*exts));
	SDL_Vulkan_GetInstanceExtensions(a->window, &next, exts);
	VkInstanceCreateInfo ici = {
		.sType = VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO,
		.pApplicationInfo = &ai,
		.enabledExtensionCount = next, .ppEnabledExtensionNames = exts,
	};
	VK_CHK(vkCreateInstance(&ici, NULL, &a->instance));
	free(exts);
	if (!SDL_Vulkan_CreateSurface(a->window, a->instance, &a->surface)) {
		fprintf(stderr, "SDL_Vulkan_CreateSurface: %s\n", SDL_GetError());
		exit(1);
	}

	uint32_t np = 0;
	VK_CHK(vkEnumeratePhysicalDevices(a->instance, &np, NULL));
	VkPhysicalDevice *pds = calloc(np, sizeof(*pds));
	VK_CHK(vkEnumeratePhysicalDevices(a->instance, &np, pds));
	uint32_t chosen = UINT32_MAX;
	for (uint32_t i = 0; i < np; i++) {
		VkPhysicalDeviceProperties p;
		VkPhysicalDeviceVulkan13Features f13 = { .sType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_3_FEATURES };
		VkPhysicalDeviceVulkan12Features f12 = { .sType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_2_FEATURES, .pNext = &f13 };
		VkPhysicalDeviceFeatures2 f2 = { .sType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_FEATURES_2, .pNext = &f12 };
		vkGetPhysicalDeviceProperties(pds[i], &p);
		vkGetPhysicalDeviceFeatures2(pds[i], &f2);
		uint32_t nq = 0;
		vkGetPhysicalDeviceQueueFamilyProperties(pds[i], &nq, NULL);
		VkQueueFamilyProperties *qs = calloc(nq, sizeof(*qs));
		vkGetPhysicalDeviceQueueFamilyProperties(pds[i], &nq, qs);
		int ok = p.apiVersion >= VK_API_VERSION_1_3 && f13.dynamicRendering &&
			 f13.synchronization2 && f12.timelineSemaphore;
		for (uint32_t q = 0; ok && q < nq; q++) {
			VkBool32 present = VK_FALSE;
			if ((qs[q].queueFlags & VK_QUEUE_GRAPHICS_BIT) &&
			    vkGetPhysicalDeviceSurfaceSupportKHR(pds[i], q, a->surface, &present) == VK_SUCCESS &&
			    present) {
				if (chosen == UINT32_MAX || p.deviceType != VK_PHYSICAL_DEVICE_TYPE_CPU) {
					chosen = i;
					a->phys = pds[i];
					a->props = p;
					a->queue_family = q;
				}
				break;
			}
		}
		free(qs);
	}
	free(pds);
	if (chosen == UINT32_MAX) {
		fprintf(stderr, "no Vulkan 1.3 device with graphics/present queue found\n");
		exit(1);
	}
	printf("Vulkan 1.3 device: %s (api %u.%u.%u, vendor %04x, device %04x)\n",
	       a->props.deviceName, VK_VERSION_MAJOR(a->props.apiVersion),
	       VK_VERSION_MINOR(a->props.apiVersion), VK_VERSION_PATCH(a->props.apiVersion),
	       a->props.vendorID, a->props.deviceID);


	VkPhysicalDeviceVulkan13Features sup13 = { .sType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_3_FEATURES };
	VkPhysicalDeviceVulkan12Features sup12 = { .sType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_2_FEATURES, .pNext = &sup13 };
	VkPhysicalDeviceFeatures2 sup2 = { .sType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_FEATURES_2, .pNext = &sup12 };
	vkGetPhysicalDeviceFeatures2(a->phys, &sup2);
	printf("features: dynamicRendering=%d synchronization2=%d timelineSemaphore=%d "
	       "bufferDeviceAddress=%d descriptorIndexing=%d shaderInt64=%d maintenance4=%d\n",
	       sup13.dynamicRendering, sup13.synchronization2, sup12.timelineSemaphore,
	       sup12.bufferDeviceAddress, sup12.descriptorIndexing, sup2.features.shaderInt64,
	       sup13.maintenance4);

	VkPhysicalDeviceVulkan13Features en13 = {
		.sType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_3_FEATURES,
		.dynamicRendering = VK_TRUE, .synchronization2 = VK_TRUE,
	};
	VkPhysicalDeviceVulkan12Features en12 = {
		.sType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_2_FEATURES,
		.pNext = &en13, .timelineSemaphore = VK_TRUE,
	};
	VkPhysicalDeviceFeatures2 en2 = {
		.sType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_FEATURES_2,
		.pNext = &en12,
	};
	float prio = 1.0f;
	VkDeviceQueueCreateInfo qci = {
		.sType = VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO,
		.queueFamilyIndex = a->queue_family, .queueCount = 1, .pQueuePriorities = &prio,
	};
	const char *dev_exts[] = { VK_KHR_SWAPCHAIN_EXTENSION_NAME };
	VkDeviceCreateInfo dci = {
		.sType = VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO,
		.pNext = &en2, .queueCreateInfoCount = 1, .pQueueCreateInfos = &qci,
		.enabledExtensionCount = 1, .ppEnabledExtensionNames = dev_exts,
	};
	VK_CHK(vkCreateDevice(a->phys, &dci, NULL, &a->dev));
	vkGetDeviceQueue(a->dev, a->queue_family, 0, &a->queue);

	uint32_t nf = 0;
	VK_CHK(vkGetPhysicalDeviceSurfaceFormatsKHR(a->phys, a->surface, &nf, NULL));
	VkSurfaceFormatKHR *fs = calloc(nf, sizeof(*fs));
	VK_CHK(vkGetPhysicalDeviceSurfaceFormatsKHR(a->phys, a->surface, &nf, fs));
	a->format = fs[0].format;
	for (uint32_t i = 0; i < nf; i++) {
		if (fs[i].format == VK_FORMAT_B8G8R8A8_UNORM ||
		    fs[i].format == VK_FORMAT_R8G8B8A8_UNORM)
			a->format = fs[i].format;
	}
	VkColorSpaceKHR cs = fs[0].colorSpace;
	for (uint32_t i = 0; i < nf; i++)
		if (fs[i].format == a->format) { cs = fs[i].colorSpace; break; }
	free(fs);

	VkSurfaceCapabilitiesKHR caps;
	VK_CHK(vkGetPhysicalDeviceSurfaceCapabilitiesKHR(a->phys, a->surface, &caps));
	a->extent.width = caps.currentExtent.width == UINT32_MAX ? (uint32_t)window_w : caps.currentExtent.width;
	a->extent.height = caps.currentExtent.height == UINT32_MAX ? (uint32_t)window_h : caps.currentExtent.height;
	uint32_t npres = 0;
	VK_CHK(vkGetPhysicalDeviceSurfacePresentModesKHR(a->phys, a->surface, &npres, NULL));
	VkPresentModeKHR *pm = calloc(npres, sizeof(*pm));
	VK_CHK(vkGetPhysicalDeviceSurfacePresentModesKHR(a->phys, a->surface, &npres, pm));
	a->has_mailbox = VK_FALSE;
	a->has_immediate = VK_FALSE;
	for (uint32_t i = 0; i < npres; i++) {
		if (pm[i] == VK_PRESENT_MODE_MAILBOX_KHR) a->has_mailbox = VK_TRUE;
		if (pm[i] == VK_PRESENT_MODE_IMMEDIATE_KHR) a->has_immediate = VK_TRUE;
	}
	VkPresentModeKHR want = VK_PRESENT_MODE_FIFO_KHR;
	if (getenv("VK4K_MAILBOX") && a->has_mailbox) want = VK_PRESENT_MODE_MAILBOX_KHR;
	free(pm);
	a->color_space = cs;
	a->present_mode = want;
	uint32_t images = caps.minImageCount + 1;
	if (caps.maxImageCount && images > caps.maxImageCount) images = caps.maxImageCount;
	VkSwapchainCreateInfoKHR sci = {
		.sType = VK_STRUCTURE_TYPE_SWAPCHAIN_CREATE_INFO_KHR,
		.surface = a->surface, .minImageCount = images, .imageFormat = a->format,
		.imageColorSpace = cs, .imageExtent = a->extent, .imageArrayLayers = 1,
		.imageUsage = VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT,
		.imageSharingMode = VK_SHARING_MODE_EXCLUSIVE,
		.preTransform = caps.currentTransform,
		.compositeAlpha = VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR,
		.presentMode = want, .clipped = VK_TRUE,
	};
	VK_CHK(vkCreateSwapchainKHR(a->dev, &sci, NULL, &a->swapchain));
	printf("present mode: %s\n", want == VK_PRESENT_MODE_MAILBOX_KHR ? "MAILBOX (vsync off)" : "FIFO (vsync on)");
	VK_CHK(vkGetSwapchainImagesKHR(a->dev, a->swapchain, &a->image_count, NULL));
	a->images = calloc(a->image_count, sizeof(*a->images));
	a->views = calloc(a->image_count, sizeof(*a->views));
	VK_CHK(vkGetSwapchainImagesKHR(a->dev, a->swapchain, &a->image_count, a->images));
	for (uint32_t i = 0; i < a->image_count; i++) {
		VkImageViewCreateInfo vi = {
			.sType = VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO, .image = a->images[i],
			.viewType = VK_IMAGE_VIEW_TYPE_2D, .format = a->format,
			.subresourceRange = { VK_IMAGE_ASPECT_COLOR_BIT, 0, 1, 0, 1 },
		};
		VK_CHK(vkCreateImageView(a->dev, &vi, NULL, &a->views[i]));
	}

	VkImageCreateInfo di = {
		.sType = VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO, .imageType = VK_IMAGE_TYPE_2D,
		.format = VK_FORMAT_D32_SFLOAT, .extent = { a->extent.width, a->extent.height, 1 },
		.mipLevels = 1, .arrayLayers = 1, .samples = VK_SAMPLE_COUNT_1_BIT,
		.tiling = VK_IMAGE_TILING_OPTIMAL, .usage = VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT,
		.sharingMode = VK_SHARING_MODE_EXCLUSIVE, .initialLayout = VK_IMAGE_LAYOUT_UNDEFINED,
	};
	VK_CHK(vkCreateImage(a->dev, &di, NULL, &a->depth_image));
	VkMemoryRequirements dr;
	vkGetImageMemoryRequirements(a->dev, a->depth_image, &dr);
	VkMemoryAllocateInfo dai = {
		.sType = VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO, .allocationSize = dr.size,
		.memoryTypeIndex = find_mem(a, dr.memoryTypeBits, VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT),
	};
	VK_CHK(vkAllocateMemory(a->dev, &dai, NULL, &a->depth_mem));
	VK_CHK(vkBindImageMemory(a->dev, a->depth_image, a->depth_mem, 0));
	VkImageViewCreateInfo dvi = {
		.sType = VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO, .image = a->depth_image,
		.viewType = VK_IMAGE_VIEW_TYPE_2D, .format = VK_FORMAT_D32_SFLOAT,
		.subresourceRange = { VK_IMAGE_ASPECT_DEPTH_BIT, 0, 1, 0, 1 },
	};
	VK_CHK(vkCreateImageView(a->dev, &dvi, NULL, &a->depth_view));
}


static void recreate_swapchain(App *a, VkPresentModeKHR mode)
{
	VK_CHK(vkDeviceWaitIdle(a->dev));
	for (uint32_t i = 0; i < a->image_count; i++)
		vkDestroyImageView(a->dev, a->views[i], NULL);
	free(a->views);
	free(a->images);
	a->views = NULL;
	a->images = NULL;
	vkDestroySwapchainKHR(a->dev, a->swapchain, NULL);
	a->swapchain = VK_NULL_HANDLE;

	VkSurfaceCapabilitiesKHR caps;
	VK_CHK(vkGetPhysicalDeviceSurfaceCapabilitiesKHR(a->phys, a->surface, &caps));
	uint32_t images = caps.minImageCount + 1;
	if (caps.maxImageCount && images > caps.maxImageCount) images = caps.maxImageCount;
	VkSwapchainCreateInfoKHR sci = {
		.sType = VK_STRUCTURE_TYPE_SWAPCHAIN_CREATE_INFO_KHR,
		.surface = a->surface, .minImageCount = images, .imageFormat = a->format,
		.imageColorSpace = a->color_space, .imageExtent = a->extent,
		.imageArrayLayers = 1, .imageUsage = VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT,
		.imageSharingMode = VK_SHARING_MODE_EXCLUSIVE,
		.preTransform = caps.currentTransform,
		.compositeAlpha = VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR,
		.presentMode = mode, .clipped = VK_TRUE,
	};
	VK_CHK(vkCreateSwapchainKHR(a->dev, &sci, NULL, &a->swapchain));
	VK_CHK(vkGetSwapchainImagesKHR(a->dev, a->swapchain, &a->image_count, NULL));
	a->images = calloc(a->image_count, sizeof(*a->images));
	a->views = calloc(a->image_count, sizeof(*a->views));
	VK_CHK(vkGetSwapchainImagesKHR(a->dev, a->swapchain, &a->image_count, a->images));
	for (uint32_t i = 0; i < a->image_count; i++) {
		VkImageViewCreateInfo vi = {
			.sType = VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO, .image = a->images[i],
			.viewType = VK_IMAGE_VIEW_TYPE_2D, .format = a->format,
			.subresourceRange = { VK_IMAGE_ASPECT_COLOR_BIT, 0, 1, 0, 1 },
		};
		VK_CHK(vkCreateImageView(a->dev, &vi, NULL, &a->views[i]));
	}
	a->present_mode = mode;
	printf("vsync toggle: present mode = %s\n",
	       mode == VK_PRESENT_MODE_FIFO_KHR ? "FIFO (ON)" :
	       mode == VK_PRESENT_MODE_MAILBOX_KHR ? "MAILBOX (OFF)" : "IMMEDIATE (OFF)");
}

static void create_pipeline(App *a)
{
	VkShaderModuleCreateInfo vsi = {
		.sType = VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO,
		.codeSize = cube_vert_spv_len, .pCode = (const uint32_t *)cube_vert_spv,
	};
	VkShaderModuleCreateInfo fsi = vsi;
	fsi.codeSize = cube_frag_spv_len;
	fsi.pCode = (const uint32_t *)cube_frag_spv;
	VK_CHK(vkCreateShaderModule(a->dev, &vsi, NULL, &a->vert_mod));
	VK_CHK(vkCreateShaderModule(a->dev, &fsi, NULL, &a->frag_mod));
	VkPipelineShaderStageCreateInfo stages[2] = {
		{ .sType = VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO,
		  .stage = VK_SHADER_STAGE_VERTEX_BIT, .module = a->vert_mod, .pName = "main" },
		{ .sType = VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO,
		  .stage = VK_SHADER_STAGE_FRAGMENT_BIT, .module = a->frag_mod, .pName = "main" },
	};
	VkPushConstantRange pc = {
		.stageFlags = VK_SHADER_STAGE_VERTEX_BIT, .offset = 0, .size = 64,
	};
	VkPipelineLayoutCreateInfo pli = {
		.sType = VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO,
		.pushConstantRangeCount = 1, .pPushConstantRanges = &pc,
	};
	VK_CHK(vkCreatePipelineLayout(a->dev, &pli, NULL, &a->layout));
	VkVertexInputBindingDescription binds[2] = {
		{ .binding = 0, .stride = 24, .inputRate = VK_VERTEX_INPUT_RATE_VERTEX },
		{ .binding = 1, .stride = 80, .inputRate = VK_VERTEX_INPUT_RATE_INSTANCE },
	};
	VkVertexInputAttributeDescription attrs[7] = {
		{ .location = 0, .binding = 0, .format = VK_FORMAT_R32G32B32_SFLOAT, .offset = 0 },
		{ .location = 1, .binding = 0, .format = VK_FORMAT_R32G32B32_SFLOAT, .offset = 12 },
		{ .location = 2, .binding = 1, .format = VK_FORMAT_R32G32B32A32_SFLOAT, .offset = 0 },
		{ .location = 3, .binding = 1, .format = VK_FORMAT_R32G32B32A32_SFLOAT, .offset = 16 },
		{ .location = 4, .binding = 1, .format = VK_FORMAT_R32G32B32A32_SFLOAT, .offset = 32 },
		{ .location = 5, .binding = 1, .format = VK_FORMAT_R32G32B32A32_SFLOAT, .offset = 48 },
		{ .location = 6, .binding = 1, .format = VK_FORMAT_R32G32B32A32_SFLOAT, .offset = 64 },
	};
	VkPipelineVertexInputStateCreateInfo vi = {
		.sType = VK_STRUCTURE_TYPE_PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO,
		.vertexBindingDescriptionCount = 2, .pVertexBindingDescriptions = binds,
		.vertexAttributeDescriptionCount = 7, .pVertexAttributeDescriptions = attrs,
	};
	VkPipelineInputAssemblyStateCreateInfo ia = {
		.sType = VK_STRUCTURE_TYPE_PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO,
		.topology = VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST,
	};
	VkPipelineViewportStateCreateInfo vp = {
		.sType = VK_STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO,
		.viewportCount = 1, .scissorCount = 1,
	};
	VkPipelineRasterizationStateCreateInfo rs = {
		.sType = VK_STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO,
		.polygonMode = VK_POLYGON_MODE_FILL, .cullMode = VK_CULL_MODE_NONE,
		.frontFace = VK_FRONT_FACE_COUNTER_CLOCKWISE, .lineWidth = 1.0f,
	};
	VkPipelineMultisampleStateCreateInfo ms = {
		.sType = VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO,
		.rasterizationSamples = VK_SAMPLE_COUNT_1_BIT,
	};
	VkPipelineDepthStencilStateCreateInfo ds = {
		.sType = VK_STRUCTURE_TYPE_PIPELINE_DEPTH_STENCIL_STATE_CREATE_INFO,
		.depthTestEnable = VK_TRUE, .depthWriteEnable = VK_TRUE,
		.depthCompareOp = VK_COMPARE_OP_LESS,
	};
	VkPipelineColorBlendAttachmentState cba = {
		.colorWriteMask = VK_COLOR_COMPONENT_R_BIT | VK_COLOR_COMPONENT_G_BIT |
				 VK_COLOR_COMPONENT_B_BIT | VK_COLOR_COMPONENT_A_BIT,
	};
	VkPipelineColorBlendStateCreateInfo cb = {
		.sType = VK_STRUCTURE_TYPE_PIPELINE_COLOR_BLEND_STATE_CREATE_INFO,
		.attachmentCount = 1, .pAttachments = &cba,
	};
	VkDynamicState dyns[2] = { VK_DYNAMIC_STATE_VIEWPORT, VK_DYNAMIC_STATE_SCISSOR };
	VkPipelineDynamicStateCreateInfo dyn = {
		.sType = VK_STRUCTURE_TYPE_PIPELINE_DYNAMIC_STATE_CREATE_INFO,
		.dynamicStateCount = 2, .pDynamicStates = dyns,
	};
	VkPipelineRenderingCreateInfo rinfo = {
		.sType = VK_STRUCTURE_TYPE_PIPELINE_RENDERING_CREATE_INFO,
		.colorAttachmentCount = 1, .pColorAttachmentFormats = &a->format,
		.depthAttachmentFormat = VK_FORMAT_D32_SFLOAT,
	};
	VkGraphicsPipelineCreateInfo gpi = {
		.sType = VK_STRUCTURE_TYPE_GRAPHICS_PIPELINE_CREATE_INFO,
		.pNext = &rinfo, .stageCount = 2, .pStages = stages,
		.pVertexInputState = &vi, .pInputAssemblyState = &ia,
		.pViewportState = &vp, .pRasterizationState = &rs,
		.pMultisampleState = &ms, .pDepthStencilState = &ds,
		.pColorBlendState = &cb, .pDynamicState = &dyn,
		.layout = a->layout, .renderPass = VK_NULL_HANDLE,
	};
	VK_CHK(vkCreateGraphicsPipelines(a->dev, VK_NULL_HANDLE, 1, &gpi, NULL, &a->pipeline));
	VkPipelineDepthStencilStateCreateInfo hds = ds;
	hds.depthTestEnable = VK_FALSE;
	hds.depthWriteEnable = VK_FALSE;
	hds.depthCompareOp = VK_COMPARE_OP_ALWAYS;
	VkGraphicsPipelineCreateInfo hgpi = gpi;
	hgpi.pDepthStencilState = &hds;
	VK_CHK(vkCreateGraphicsPipelines(a->dev, VK_NULL_HANDLE, 1, &hgpi, NULL, &a->hud_pipeline));
}

static void create_resources(App *a)
{
	float *cube = calloc(36 * 6, sizeof(float));
	make_cube_mesh(cube);
	make_buffer(a, 36 * 6 * sizeof(float), VK_BUFFER_USAGE_VERTEX_BUFFER_BIT,
		    VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT,
		    &a->vb, &a->vb_mem);
	void *p;
	VK_CHK(vkMapMemory(a->dev, a->vb_mem, 0, 36 * 6 * sizeof(float), 0, &p));
	memcpy(p, cube, 36 * 6 * sizeof(float));
	vkUnmapMemory(a->dev, a->vb_mem);
	free(cube);
	make_buffer(a, (VkDeviceSize)MAX_INSTANCES * 20 * sizeof(float),
		    VK_BUFFER_USAGE_VERTEX_BUFFER_BIT,
		    VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT,
		    &a->inst_buf, &a->inst_mem);
	VK_CHK(vkMapMemory(a->dev, a->inst_mem, 0,
			   (VkDeviceSize)MAX_INSTANCES * 20 * sizeof(float), 0, &a->inst_map));
	a->inst_count = 1;

	VkSemaphoreCreateInfo si = { .sType = VK_STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO };
	VK_CHK(vkCreateSemaphore(a->dev, &si, NULL, &a->img_avail));
	VK_CHK(vkCreateSemaphore(a->dev, &si, NULL, &a->render_done));
	VkSemaphoreTypeCreateInfo st = {
		.sType = VK_STRUCTURE_TYPE_SEMAPHORE_TYPE_CREATE_INFO,
		.semaphoreType = VK_SEMAPHORE_TYPE_TIMELINE, .initialValue = 0,
	};
	si.pNext = &st;
	VK_CHK(vkCreateSemaphore(a->dev, &si, NULL, &a->timeline));
	VkCommandPoolCreateInfo ci = {
		.sType = VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO,
		.flags = VK_COMMAND_POOL_CREATE_RESET_COMMAND_BUFFER_BIT,
		.queueFamilyIndex = a->queue_family,
	};
	VK_CHK(vkCreateCommandPool(a->dev, &ci, NULL, &a->pool));
	VkCommandBufferAllocateInfo cai = {
		.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO,
		.commandPool = a->pool, .level = VK_COMMAND_BUFFER_LEVEL_PRIMARY,
		.commandBufferCount = 1,
	};
	VK_CHK(vkAllocateCommandBuffers(a->dev, &cai, &a->cmd));
}

static void image_barrier(VkCommandBuffer cmd, VkImage image,
			  VkImageAspectFlags aspect, VkImageLayout oldl, VkImageLayout newl,
			  VkPipelineStageFlags2 src_stage, VkAccessFlags2 src_access,
			  VkPipelineStageFlags2 dst_stage, VkAccessFlags2 dst_access)
{
	VkImageMemoryBarrier2 b = {
		.sType = VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER_2,
		.srcStageMask = src_stage, .srcAccessMask = src_access,
		.dstStageMask = dst_stage, .dstAccessMask = dst_access,
		.oldLayout = oldl, .newLayout = newl,
		.srcQueueFamilyIndex = VK_QUEUE_FAMILY_IGNORED,
		.dstQueueFamilyIndex = VK_QUEUE_FAMILY_IGNORED,
		.image = image, .subresourceRange = { aspect, 0, 1, 0, 1 },
	};
	VkDependencyInfo d = {
		.sType = VK_STRUCTURE_TYPE_DEPENDENCY_INFO,
		.imageMemoryBarrierCount = 1, .pImageMemoryBarriers = &b,
	};
	vkCmdPipelineBarrier2(cmd, &d);
}

static void record_frame(App *a, uint32_t index, float angle, int fps, int vsync_on)
{
	VK_CHK(vkResetCommandBuffer(a->cmd, 0));
	VkCommandBufferBeginInfo bi = {
		.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO,
		.flags = VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT,
	};
	VK_CHK(vkBeginCommandBuffer(a->cmd, &bi));
	image_barrier(a->cmd, a->images[index], VK_IMAGE_ASPECT_COLOR_BIT,
		      VK_IMAGE_LAYOUT_UNDEFINED, VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL,
		      VK_PIPELINE_STAGE_2_NONE, 0,
		      VK_PIPELINE_STAGE_2_COLOR_ATTACHMENT_OUTPUT_BIT,
		      VK_ACCESS_2_COLOR_ATTACHMENT_WRITE_BIT);
	image_barrier(a->cmd, a->depth_image, VK_IMAGE_ASPECT_DEPTH_BIT,
		      VK_IMAGE_LAYOUT_UNDEFINED, VK_IMAGE_LAYOUT_DEPTH_ATTACHMENT_OPTIMAL,
		      VK_PIPELINE_STAGE_2_NONE, 0,
		      VK_PIPELINE_STAGE_2_EARLY_FRAGMENT_TESTS_BIT | VK_PIPELINE_STAGE_2_LATE_FRAGMENT_TESTS_BIT,
		      VK_ACCESS_2_DEPTH_STENCIL_ATTACHMENT_WRITE_BIT);
	VkRenderingAttachmentInfo ca = {
		.sType = VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO,
		.imageView = a->views[index], .imageLayout = VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL,
		.loadOp = VK_ATTACHMENT_LOAD_OP_CLEAR, .storeOp = VK_ATTACHMENT_STORE_OP_STORE,
		.clearValue = { .color = { { 0.01f, 0.02f, 0.05f, 1.0f } } },
	};
	VkRenderingAttachmentInfo da = {
		.sType = VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO,
		.imageView = a->depth_view, .imageLayout = VK_IMAGE_LAYOUT_DEPTH_ATTACHMENT_OPTIMAL,
		.loadOp = VK_ATTACHMENT_LOAD_OP_CLEAR, .storeOp = VK_ATTACHMENT_STORE_OP_DONT_CARE,
		.clearValue = { .depthStencil = { 1.0f, 0 } },
	};
	VkRenderingInfo ri = {
		.sType = VK_STRUCTURE_TYPE_RENDERING_INFO,
		.renderArea = { { 0, 0 }, a->extent }, .layerCount = 1,
		.colorAttachmentCount = 1, .pColorAttachments = &ca, .pDepthAttachment = &da,
	};
	vkCmdBeginRendering(a->cmd, &ri);
	VkViewport vp = { 0, 0, (float)a->extent.width, (float)a->extent.height, 0, 1 };
	VkRect2D sc = { { 0, 0 }, a->extent };
	vkCmdSetViewport(a->cmd, 0, 1, &vp);
	vkCmdSetScissor(a->cmd, 0, 1, &sc);
	build_scene(a, angle);
	build_hud(a, fps, vsync_on);
	VkDeviceSize offsets[2] = { 0, 0 };
	VkBuffer bufs[2] = { a->vb, a->inst_buf };
	vkCmdBindVertexBuffers(a->cmd, 0, 2, bufs, offsets);
	vkCmdBindPipeline(a->cmd, VK_PIPELINE_BIND_POINT_GRAPHICS, a->pipeline);
	float vpm[16];
	make_viewproj(vpm, a->extent.width, a->extent.height);
	vkCmdPushConstants(a->cmd, a->layout, VK_SHADER_STAGE_VERTEX_BIT, 0, 64, vpm);
	vkCmdDraw(a->cmd, 36, a->scene_count, 0, 0);

	/* Screen-space HUD: flip Y into Vulkan NDC and disable depth test. */
	float hud_m[16];
	mat4_identity(hud_m);
	hud_m[5] = -1.0f;
	vkCmdBindPipeline(a->cmd, VK_PIPELINE_BIND_POINT_GRAPHICS, a->hud_pipeline);
	vkCmdPushConstants(a->cmd, a->layout, VK_SHADER_STAGE_VERTEX_BIT, 0, 64, hud_m);
	vkCmdDraw(a->cmd, 36, a->inst_count - a->scene_count, 0, a->scene_count);
	vkCmdEndRendering(a->cmd);
	image_barrier(a->cmd, a->images[index], VK_IMAGE_ASPECT_COLOR_BIT,
		      VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL, VK_IMAGE_LAYOUT_PRESENT_SRC_KHR,
		      VK_PIPELINE_STAGE_2_COLOR_ATTACHMENT_OUTPUT_BIT,
		      VK_ACCESS_2_COLOR_ATTACHMENT_WRITE_BIT,
		      VK_PIPELINE_STAGE_2_BOTTOM_OF_PIPE_BIT, 0);
	VK_CHK(vkEndCommandBuffer(a->cmd));
}

int main(int argc, char **argv)
{
	int display = -1;
	float seconds = 6.0f;
	for (int i = 1; i < argc; i++) {
		if (!strcmp(argv[i], "--display") && i + 1 < argc) display = atoi(argv[++i]);
		else if (!strcmp(argv[i], "--seconds") && i + 1 < argc) seconds = atof(argv[++i]);
		else if (!strcmp(argv[i], "--mailbox")) setenv("VK4K_MAILBOX", "1", 1);
		else if (!strcmp(argv[i], "--x11")) setenv("SDL_VIDEODRIVER", "x11", 1);
		else if (!strcmp(argv[i], "--wayland")) setenv("SDL_VIDEODRIVER", "wayland", 1);
		else if (!strcmp(argv[i], "--help")) {
			printf("usage: %s [--display N] [--seconds N] [--mailbox]\n", argv[0]);
			return 0;
		}
	}
	if (!getenv("SDL_VIDEODRIVER") && getenv("WAYLAND_DISPLAY"))
		setenv("SDL_VIDEODRIVER", "wayland", 1);
	if (SDL_Init(SDL_INIT_VIDEO | SDL_INIT_EVENTS) != 0) {
		fprintf(stderr, "SDL_Init: %s\n", SDL_GetError());
		return 1;
	}
	SDL_SetHint(SDL_HINT_VIDEO_X11_NET_WM_BYPASS_COMPOSITOR, "0");
	int nd = SDL_GetNumVideoDisplays();
	printf("SDL video displays: %d (driver=%s)\n", nd, SDL_GetCurrentVideoDriver());
	int chosen = display;
	for (int i = 0; i < nd; i++) {
		SDL_Rect r;
		SDL_DisplayMode dm;
		SDL_GetDisplayBounds(i, &r);
		SDL_GetDesktopDisplayMode(i, &dm);
		printf("  display %d: %dx%d at %d,%d  mode=%dx%d@%d\n", i, r.w, r.h,
		       r.x, r.y, dm.w, dm.h, dm.refresh_rate);
		if (chosen < 0 && dm.w >= 3840 && dm.h >= 2160) chosen = i;
	}
	if (chosen < 0) chosen = 0;
	if (chosen >= nd) {
		fprintf(stderr, "no such display index %d\n", chosen);
		SDL_Quit();
		return 1;
	}
	SDL_Rect bounds;
	SDL_GetDisplayBounds(chosen, &bounds);
	SDL_DisplayMode dm0;
	SDL_GetDesktopDisplayMode(chosen, &dm0);
	SDL_Window *win = SDL_CreateWindow("vk4k-test  [ESC 退出 | V 垂直同步]", SDL_WINDOWPOS_CENTERED_DISPLAY(chosen),
					   SDL_WINDOWPOS_CENTERED_DISPLAY(chosen),
					   dm0.w, dm0.h,
					   SDL_WINDOW_SHOWN | SDL_WINDOW_VULKAN |
					   SDL_WINDOW_FULLSCREEN);
	if (!win) {
		fprintf(stderr, "SDL_CreateWindow: %s\n", SDL_GetError());
		SDL_Quit();
		return 1;
	}
	int w = 0, h = 0;
	/* X11 fullscreen is applied asynchronously by the window manager. */
	for (int wait = 0; wait < 100; wait++) {
		SDL_PumpEvents();
		SDL_Vulkan_GetDrawableSize(win, &w, &h);
		if (w == dm0.w && h == dm0.h)
			break;
		SDL_Delay(20);
	}
	printf("fullscreen window on display %d: drawable %dx%d (bounds %dx%d)\n",
	       chosen, w, h, bounds.w, bounds.h);
	App app = {0};
	app.window = win;
	create_context(&app, w, h);
	printf("swapchain: %ux%u format %d, %u images\n", app.extent.width,
	       app.extent.height, app.format, app.image_count);
	create_pipeline(&app);
	create_resources(&app);

	uint64_t freq = SDL_GetPerformanceFrequency();
	uint64_t t0 = SDL_GetPerformanceCounter();
	uint64_t tl_start = t0;
	double min_ms = 1e9, max_ms = 0, first_frame = 0;
	unsigned frames = 0;
	uint64_t frame_serial = 0;
	int quit = 0;
	int do_toggle = 0;
	int fps_cur = 0;
	uint64_t fps_start = t0;
	unsigned fps_window = 0;
	while (!quit) {
		SDL_Event ev;
		do_toggle = 0;
		while (SDL_PollEvent(&ev)) {
			if (ev.type == SDL_QUIT) {
				quit = 1;
			} else if (ev.type == SDL_KEYDOWN) {
				if (ev.key.keysym.sym == SDLK_ESCAPE)
					quit = 1;
				else if (ev.key.keysym.sym == SDLK_v)
					do_toggle = 1;
			}
		}
		if (quit) break;
		if (do_toggle) {
			VkPresentModeKHR next;
			if (app.present_mode == VK_PRESENT_MODE_FIFO_KHR) {
				if (app.has_mailbox)
					next = VK_PRESENT_MODE_MAILBOX_KHR;
				else if (app.has_immediate)
					next = VK_PRESENT_MODE_IMMEDIATE_KHR;
				else
					next = VK_PRESENT_MODE_FIFO_KHR;
			} else {
				next = VK_PRESENT_MODE_FIFO_KHR;
			}
			if (next != app.present_mode)
				recreate_swapchain(&app, next);
			else
				printf("vsync toggle: no alternative present mode\n");
		}
		uint32_t idx;
		VkResult ar = vkAcquireNextImageKHR(app.dev, app.swapchain, 1000000000ULL,
						    app.img_avail, VK_NULL_HANDLE, &idx);
		if (ar != VK_SUCCESS && ar != VK_SUBOPTIMAL_KHR) {
			fprintf(stderr, "vkAcquireNextImageKHR: %d\n", ar);
			break;
		}
		float angle = (float)frame_serial / 60.0f;
		record_frame(&app, idx, angle, fps_cur, app.present_mode == VK_PRESENT_MODE_FIFO_KHR);
		frame_serial++;
		VkSemaphoreSubmitInfo wait = {
			.sType = VK_STRUCTURE_TYPE_SEMAPHORE_SUBMIT_INFO,
			.semaphore = app.img_avail,
			.stageMask = VK_PIPELINE_STAGE_2_COLOR_ATTACHMENT_OUTPUT_BIT,
		};
		VkSemaphoreSubmitInfo sigs[2] = {
			{ .sType = VK_STRUCTURE_TYPE_SEMAPHORE_SUBMIT_INFO,
			  .semaphore = app.render_done,
			  .stageMask = VK_PIPELINE_STAGE_2_COLOR_ATTACHMENT_OUTPUT_BIT },
			{ .sType = VK_STRUCTURE_TYPE_SEMAPHORE_SUBMIT_INFO,
			  .semaphore = app.timeline, .value = frame_serial,
			  .stageMask = VK_PIPELINE_STAGE_2_ALL_COMMANDS_BIT },
		};
		VkCommandBufferSubmitInfo cbi = {
			.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_SUBMIT_INFO,
			.commandBuffer = app.cmd,
		};
		VkSubmitInfo2 si = {
			.sType = VK_STRUCTURE_TYPE_SUBMIT_INFO_2,
			.waitSemaphoreInfoCount = 1, .pWaitSemaphoreInfos = &wait,
			.commandBufferInfoCount = 1, .pCommandBufferInfos = &cbi,
			.signalSemaphoreInfoCount = 2, .pSignalSemaphoreInfos = sigs,
		};
		VK_CHK(vkQueueSubmit2(app.queue, 1, &si, VK_NULL_HANDLE));
		VkPresentInfoKHR pi = {
			.sType = VK_STRUCTURE_TYPE_PRESENT_INFO_KHR,
			.waitSemaphoreCount = 1, .pWaitSemaphores = &app.render_done,
			.swapchainCount = 1, .pSwapchains = &app.swapchain, .pImageIndices = &idx,
		};
		VkResult pr = vkQueuePresentKHR(app.queue, &pi);
		if (pr != VK_SUCCESS) {
			fprintf(stderr, "vkQueuePresentKHR: %d\n", pr);
			break;
		}
		VkSemaphoreWaitInfo wi = {
			.sType = VK_STRUCTURE_TYPE_SEMAPHORE_WAIT_INFO,
			.semaphoreCount = 1, .pSemaphores = &app.timeline, .pValues = &frame_serial,
		};
		VK_CHK(vkWaitSemaphores(app.dev, &wi, 1000000000ULL));
		uint64_t now = SDL_GetPerformanceCounter();
		double ms = (double)(now - t0) * 1000.0 / (double)freq;
		if (!frames) {
			first_frame = ms;
			min_ms = ms;
		} else if (ms < min_ms) {
			min_ms = ms;
		}
		if (ms > max_ms) max_ms = ms;
		frames++;
		fps_window++;
		if ((double)(now - fps_start) / (double)freq >= 0.5) {
			fps_cur = (int)lround((double)fps_window * (double)freq /
					      (double)(now - fps_start));
			fps_window = 0;
			fps_start = now;
		}
		t0 = now;
		if ((double)(now - tl_start) / (double)freq >= seconds) break;
		if (frames % 60 == 0)
			printf("  frame %u, %.1f FPS\n", frames,
			       (double)frames / ((double)(now - tl_start) / (double)freq));
	}
	VK_CHK(vkDeviceWaitIdle(app.dev));
	double total = (double)(SDL_GetPerformanceCounter() - tl_start) / (double)freq;
	printf("RESULT: extent=%ux%u frames=%u seconds=%.2f avg_fps=%.2f min_frame_ms=%.3f max_frame_ms=%.3f first_frame_ms=%.1f\n",
	       app.extent.width, app.extent.height, frames, total, frames / total,
	       min_ms, max_ms, first_frame);
	SDL_Quit();
	return frames > 0 ? 0 : 1;
}
