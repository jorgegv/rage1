#ifndef _THEMES_H
#define _THEMES_H

#include <stdint.h>

// the colour themes: each platform has its own themes.c

extern uint8_t theme;			// the one chosen, from 0
extern const uint8_t num_themes;
extern char * const theme_names[];	// all with the same length

// sets the colours of the theme
void set_theme( void );

#endif // _THEMES_H
