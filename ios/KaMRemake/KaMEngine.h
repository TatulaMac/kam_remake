// C API of the KaM Remake engine (libkamcore.a, Free Pascal), see android/pascal/KM_AndroidExports.pas
// in the engine repository. Every kam_* call must come from the engine thread (KaMGLView render thread).
#pragma once

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    void (*ShowMessage)(const char *title, const char *text);
    void (*ClipboardSet)(const char *text);
    const char *(*ClipboardGet)(void); // returned string owned by the host, valid until the next call
    void (*OpenURL)(const char *url);
    void (*Quit)(void);
    void (*PlayVideo)(const char *path, int volume, int stretch);
    void (*StopVideo)(void);
} kam_host_callbacks;

enum { KAM_TOUCH_DOWN = 0, KAM_TOUCH_MOVE = 1, KAM_TOUCH_UP = 2, KAM_TOUCH_CANCEL = 3,
       KAM_TOUCH_POINTER_DOWN = 5, KAM_TOUCH_POINTER_UP = 6 };
enum { KAM_KEY_DOWN = 0, KAM_KEY_UP = 1 };
enum { KAM_MOUSE_DOWN = 0, KAM_MOUSE_MOVE = 1, KAM_MOUSE_UP = 2 };

void kam_set_callbacks(kam_host_callbacks *cb);
int kam_init(const char *dataDir, int width, int height);
void kam_frame(void);
void kam_resize(int width, int height);
// Drawable pixels per game pixel (iOS, before kam_init / kam_resize)
void kam_set_pixel_scale(float scale);
void kam_pause(void);
void kam_resume(void);
void kam_shutdown(void);
void kam_touch(int action, int pointerCount, float x0, float y0, float x1, float y1);
void kam_mouse(int action, int button, int x, int y);
void kam_wheel(int steps, int x, int y);
void kam_key(int action, int virtualKey, int shift);
void kam_char(int unicodeChar);
void kam_back(void);
int kam_text_input_active(void);
void kam_video_finished(void);
int kam_in_game(void);
int kam_text_input_bottom(void);
int kam_text_field_tapped(void);
void kam_selftest(const char *mode);

// Implemented by the host: engine log lines (KMAndroidLog.ALog on iOS)
void kam_host_log(const char *text);

// gl4es (libgl4es.a), not all of it is in gl4esinit.h
void gl4es_pre_swap(void);
void gl4es_post_swap(void);

#ifdef __cplusplus
}
#endif
