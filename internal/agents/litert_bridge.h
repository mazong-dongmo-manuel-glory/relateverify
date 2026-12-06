#ifndef RELATEVERIFY_LITERT_BRIDGE_H
#define RELATEVERIFY_LITERT_BRIDGE_H

#include <stdint.h>

int rv_litert_open(const char *library_path, const char *model_path, uintptr_t *engine_out);
// Sends one message in a fresh conversation. message_json is a LiteRT-LM
// conversation message ({"role":"user","content":[{"type":"text","text":…}]});
// system_json is the content of the system instruction, or NULL for none.
int rv_litert_answer(uintptr_t engine, const char *system_json, const char *message_json, char **answer_out);
void rv_litert_free_string(char *value);
void rv_litert_close(uintptr_t engine);
const char *rv_litert_error(void);

#endif
