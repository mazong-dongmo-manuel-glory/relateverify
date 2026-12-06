#include "litert_bridge.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#if defined(_WIN32)
#include <windows.h>
typedef HMODULE rv_lib;
static rv_lib rv_open_library(const char *path) { return LoadLibraryA(path); }
static void *rv_symbol(rv_lib lib, const char *name) { return (void *)GetProcAddress(lib, name); }
static void rv_close_library(rv_lib lib) { if (lib) FreeLibrary(lib); }
#else
#include <dlfcn.h>
typedef void *rv_lib;
static rv_lib rv_open_library(const char *path) { return dlopen(path, RTLD_NOW | RTLD_LOCAL); }
static void *rv_symbol(rv_lib lib, const char *name) { return dlsym(lib, name); }
static void rv_close_library(rv_lib lib) { if (lib) dlclose(lib); }
#endif

typedef int (*settings_create_fn)(const char *, const char *, const char *, const char *, void **);
typedef void (*settings_delete_fn)(void *);
typedef int (*engine_create_fn)(const void *, void **);
typedef void (*engine_delete_fn)(void *);
typedef int (*config_create_fn)(void **);
typedef void (*config_delete_fn)(void *);
typedef int (*config_system_fn)(void *, const char *);
typedef int (*conversation_create_fn)(void *, void *, void **);
typedef void (*conversation_delete_fn)(void *);
typedef int (*conversation_send_fn)(void *, const char *, const char *, const void *, void **);
typedef int (*response_string_fn)(const void *, const char **);
typedef void (*response_delete_fn)(void *);
typedef const char *(*last_error_fn)(void);

typedef struct {
  rv_lib lib;
  void *engine;
  settings_delete_fn settings_delete;
  engine_delete_fn engine_delete;
  config_create_fn config_create;
  config_delete_fn config_delete;
  config_system_fn config_system;
  conversation_create_fn conversation_create;
  conversation_delete_fn conversation_delete;
  conversation_send_fn conversation_send;
  response_string_fn response_string;
  response_delete_fn response_delete;
  last_error_fn last_error;
} rv_litert;

static _Thread_local char rv_err[512];
static void rv_set_error(const char *message, int status) {
  snprintf(rv_err, sizeof(rv_err), "%s (LiteRT-LM status %d)", message ? message : "LiteRT-LM error", status);
}
const char *rv_litert_error(void) { return rv_err; }

#define RV_LOAD(dst, lib, sym) do { *(void **)(&(dst)) = rv_symbol((lib), (sym)); if (!(dst)) { snprintf(rv_err, sizeof(rv_err), "LiteRT-LM API missing: %s", (sym)); goto fail; } } while (0)

int rv_litert_open(const char *library_path, const char *model_path, uintptr_t *engine_out) {
  rv_lib lib = rv_open_library(library_path);
  if (!lib) { snprintf(rv_err, sizeof(rv_err), "Impossible de charger LiteRT-LM : %s", library_path); return 1; }
  settings_create_fn settings_create = NULL;
  settings_delete_fn settings_delete = NULL;
  engine_create_fn engine_create = NULL;
  engine_delete_fn engine_delete = NULL;
  RV_LOAD(settings_create, lib, "litert_lm_engine_settings_create");
  RV_LOAD(settings_delete, lib, "litert_lm_engine_settings_delete");
  RV_LOAD(engine_create, lib, "litert_lm_engine_create");
  RV_LOAD(engine_delete, lib, "litert_lm_engine_delete");
  rv_litert *runtime = calloc(1, sizeof(rv_litert));
  if (!runtime) { snprintf(rv_err, sizeof(rv_err), "Mémoire insuffisante pour LiteRT-LM"); goto fail; }
  runtime->lib = lib;
  runtime->settings_delete = settings_delete;
  runtime->engine_delete = engine_delete;
  RV_LOAD(runtime->config_create, lib, "litert_lm_conversation_config_create");
  RV_LOAD(runtime->config_delete, lib, "litert_lm_conversation_config_delete");
  RV_LOAD(runtime->config_system, lib, "litert_lm_conversation_config_set_system_message");
  RV_LOAD(runtime->conversation_create, lib, "litert_lm_conversation_create");
  RV_LOAD(runtime->conversation_delete, lib, "litert_lm_conversation_delete");
  RV_LOAD(runtime->conversation_send, lib, "litert_lm_conversation_send_message");
  RV_LOAD(runtime->response_string, lib, "litert_lm_json_response_get_string");
  RV_LOAD(runtime->response_delete, lib, "litert_lm_json_response_delete");
  RV_LOAD(runtime->last_error, lib, "litert_lm_get_last_error_message");
  void *settings = NULL;
  int status = settings_create(model_path, "gpu", NULL, NULL, &settings);
  if (status != 0) status = settings_create(model_path, "cpu", NULL, NULL, &settings);
  if (status != 0) { rv_set_error(runtime->last_error(), status); free(runtime); goto fail; }
  status = engine_create(settings, &runtime->engine);
  settings_delete(settings);
  if (status != 0) {
    status = settings_create(model_path, "cpu", NULL, NULL, &settings);
    if (status == 0) {
      status = engine_create(settings, &runtime->engine);
      settings_delete(settings);
    }
  }
  if (status != 0) { rv_set_error(runtime->last_error(), status); free(runtime); goto fail; }
  *engine_out = (uintptr_t)runtime;
  return 0;
fail:
  rv_close_library(lib);
  return 1;
}

int rv_litert_answer(uintptr_t handle, const char *prompt, char **answer_out) {
  rv_litert *runtime = (rv_litert *)handle;
  void *config = NULL, *conversation = NULL, *response = NULL;
  int status = runtime->config_create(&config);
  if (status != 0) { rv_set_error(runtime->last_error(), status); return status; }
  const char *system = "{\"role\":\"system\",\"parts\":[{\"text\":\"Tu es un guide d'archives historiques. Réponds dans la langue de la question avec précision et nuance. Appuie chaque affirmation uniquement sur les faits fournis. Indique les incertitudes et les limites des sources. N'invente aucun fait.\"}]}";
  status = runtime->config_system(config, system);
  if (status == 0) status = runtime->conversation_create(runtime->engine, config, &conversation);
  runtime->config_delete(config);
  if (status != 0) { rv_set_error(runtime->last_error(), status); return status; }
  status = runtime->conversation_send(conversation, prompt, NULL, NULL, &response);
  if (status != 0) { rv_set_error(runtime->last_error(), status); runtime->conversation_delete(conversation); return status; }
  const char *json = NULL;
  status = runtime->response_string(response, &json);
  if (status == 0 && json) *answer_out = strdup(json);
  else rv_set_error(runtime->last_error(), status);
  runtime->response_delete(response);
  runtime->conversation_delete(conversation);
  return status;
}

void rv_litert_free_string(char *value) { free(value); }

void rv_litert_close(uintptr_t handle) {
  rv_litert *runtime = (rv_litert *)handle;
  if (!runtime) return;
  runtime->engine_delete(runtime->engine);
  rv_close_library(runtime->lib);
  free(runtime);
}
