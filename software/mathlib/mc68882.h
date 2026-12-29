/* mc68882.h - the two extra functions in the MC68882 math libraries.
 *
 * Works with both mc68882_f32.asm (float) and mc68882_f64.asm (double).
 * Ordinary math needs nothing from here: use + - * / and math.h as usual.
 */
#ifndef MC68882_H
#define MC68882_H

/* Find and reset the card. Call it once, before any floating point.
 * Returns 0 if the card answered, or an error code if it didn't. */
extern int fpu_start(void);

/* The last error, or 0 if there hasn't been one. Reading it clears it.
 * A math operation that fails gives 0 as its answer, so check this after
 * anything important. */
extern int fpu_errno(void);

#endif
