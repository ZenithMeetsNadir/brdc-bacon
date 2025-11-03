#include <inttypes.h>
#include <stddef.h>

/// @brief Initialize the broadcasting library.
/// @return Currently only `1` as in success.
uint8_t brdc_init();

/// @brief Deinitialize the broadcasting library.
void brdc_deinit();

/// @brief Enable logging of internal events to standard output.
void brdc_enableLogging();

/// @return A null terminated string describing the last error that occurred. `null` if not initialized.
const char * brdc_getError();

/// @brief Starts broadcasting the given message on the specified port.
/// @return Id of the created server on success, `0` on failure.
uint16_t brdc_startBrdcast(uint16_t port, const char * msg, size_t msg_len);

/// @brief Shuts down a single broadcasting server given by its id.
void brdc_stopBrdcast(uint16_t sid);