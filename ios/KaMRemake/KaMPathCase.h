// Case-insensitive file names for the engine (see KaMPathCase.c).
#pragma once

#ifdef __cplusplus
extern "C" {
#endif

// Paths below aRoot (the game folder) are resolved ignoring case when the exact name does not exist
void KaMPathCaseSetRoot(const char *aRoot);

#ifdef __cplusplus
}
#endif
