#ifndef RELATEVERIFY_LITERT_BRIDGE_H
#define RELATEVERIFY_LITERT_BRIDGE_H

#include <stdint.h>

int rv_litert_open(const char *library_path, const char *model_path, uintptr_t *engine_out);
int rv_litert_answer(uintptr_t engine, const char *prompt, char **answer_out);
void rv_litert_free_string(char *value);
void rv_litert_close(uintptr_t engine);
const char *rv_litert_error(void);

#endif
