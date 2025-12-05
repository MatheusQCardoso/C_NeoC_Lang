/*
 * SUPER C — C11 feature playground
 * Build: cc -std=c11 -Wall -Wextra -Wpedantic super_c_playground.c -o super_c
 *
 * A reference file for experimenting with language design. Some constructs
 * are deliberately commented out because they are platform-dependent or
 * require special handling. See the final index for additional C topics.
 */
#include <assert.h>
#include <complex.h>
#include <errno.h>
#include <inttypes.h>
#include <limits.h>
#include <math.h>
#include <setjmp.h>
#include <signal.h>
#include <stdarg.h>
#include <stdatomic.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <wchar.h>

/* 1. Preprocessor */
#define SC_VERSION 1
#define SC_STR_IMPL(x) #x
#define SC_STR(x) SC_STR_IMPL(x)
#define SC_CAT_IMPL(a,b) a##b
#define SC_CAT(a,b) SC_CAT_IMPL(a,b)
#define SC_MIN(a,b) ((a) < (b) ? (a) : (b))
#define SC_COUNT(a) (sizeof(a) / sizeof((a)[0]))
#define SC_LOG(...) do { fprintf(stderr, __VA_ARGS__); } while (0)
#if defined(__STDC_VERSION__) && __STDC_VERSION__ >= 201112L
# define SC_C11 1
#else
# define SC_C11 0
#endif
#ifndef SC_CONFIG
# define SC_CONFIG "default"
#endif
/* #include "local_header.h" */
/* #error, #line, #pragma, _Pragma, #if/#elif/#else/#endif */

/* 2. Fundamental types, literals, qualifiers, declarations */
static char c; static signed char sc; static unsigned char uc;
static short s; static unsigned short us; static int i; static unsigned int ui;
static long l; static unsigned long ul; static long long ll;
static unsigned long long ull;
static float f; static double d; static long double ld;
static bool boolean;
static int8_t i8; static uint8_t u8; static int16_t i16; static uint16_t u16;
static int32_t i32; static uint32_t u32; static int64_t i64; static uint64_t u64;
static size_t size_value; static ptrdiff_t difference;
static intptr_t iptr; static uintptr_t uptr;
static const int constant = 42;
static volatile sig_atomic_t signal_flag;
static int *restrict restricted_pointer;
static int internal_linkage = 1;
int external_linkage = 2;

/* 3. Operators and expressions */
static int operators(int a, int b)
{
    int r = 0;
    r = a + b; r = a - b; r = a * b;
    if (b) { r += a / b; r += a % b; }
    r = +r; r = -r; r = !r; r = ~r;
    ++r; r--; r += (a << 1); r += (b >> 1);
    r += (a & b); r += (a | b); r += (a ^ b);
    r += (a == b); r += (a != b); r += (a < b); r += (a <= b);
    r += (a > b); r += (a >= b); r += (a && b); r += (a || b);
    r += (a ? b : 0);
    r = (a = 1, b = 2, a + b); /* comma */
    r += sizeof r; r += _Alignof(max_align_t);
    return r;
}

/* 4. Arrays, strings, pointers, pointer arithmetic */
static int fixed_array[5] = {1,2,3,4,5};
static int zero_array[8];
static int matrix[2][3] = {{1,2,3},{4,5,6}};
static const char *words[] = {"one", "two", "three"};
static char mutable_string[] = "mutable";
static const char *string_literal = "literal";
static int pointer_demo(void)
{
    int a[] = {10,20,30,40};
    int *p = a;
    const int *pointer_to_const = a;
    int *const const_pointer = a;
    const int *const both_const = a;
    int x = a[0] + *(p + 1) + pointer_to_const[2];
    x += const_pointer[0] + both_const[1];
    p++; p[1] = 99;
    int *address = &a[0];
    ptrdiff_t delta = &a[3] - &a[0];
    int *nullable = NULL;
    if (!nullable) nullable = address;
    void *generic_pointer = a;
    int *restored = (int *)generic_pointer;
    char text[32] = "hello";
    strncat(text, " world", sizeof text - strlen(text) - 1);
    x += (int)strlen(text) + strcmp(text, "hello world");
    wchar_t wide[] = L"wide";
    x += (int)wcslen(wide);
    return x + (int)delta + *nullable + *restored;
}

/* 5. Structs, unions, enums, typedefs, bit-fields, flexible arrays */
typedef unsigned long UserId;
typedef enum Color { RED, GREEN = 4, BLUE } Color;
typedef struct Point { double x, y; } Point;
typedef struct Rectangle { Point origin; double width, height; } Rectangle;
typedef union Number { int integer; float real; unsigned char bytes[sizeof(float)]; } Number;
typedef struct Flags {
    unsigned readable:1, writable:1, executable:1, reserved:5;
} Flags;
typedef struct Node Node;
struct Node { int value; Node *next; };
typedef struct ByteBuffer { size_t length; unsigned char data[]; } ByteBuffer;
static int aggregate_demo(void)
{
    Point p = {.x=3.0, .y=4.0};
    Rectangle r = {.origin=p, .width=8.0, .height=6.0};
    Number n = {.integer=123};
    Flags flags = {.readable=1, .writable=1};
    Color color = GREEN;
    Point *compound_literal = &(Point){.x=7.0, .y=9.0};
    return (int)(r.width+r.height+n.integer+flags.readable+color+compound_literal->x);
}

/* 6. Functions, prototypes, recursion, callbacks, variadic functions */
static int add(int, int);
static unsigned long long factorial(unsigned);
static int increment(int x) { return x + 1; }
static void apply(int *values, size_t n, int (*fn)(int))
{
    for (size_t k=0; k<n; ++k) values[k] = fn(values[k]);
}
static int sum_variadic(size_t n, ...)
{
    int total=0; va_list ap; va_start(ap,n);
    for (size_t k=0; k<n; ++k) total += va_arg(ap,int);
    va_end(ap); return total;
}
typedef int (*BinaryOperation)(int,int);
static int calculate(BinaryOperation fn, int a, int b) { return fn(a,b); }
static inline int square(int x) { return x*x; }
static int add(int a, int b) { return a+b; }
static unsigned long long factorial(unsigned n)
{
    return n < 2 ? 1ULL : (unsigned long long)n * factorial(n-1);
}
_Noreturn static void panic(const char *message)
{	
    SC_LOG("fatal: %s\n", message); exit(EXIT_FAILURE);
}

/* 7. Control flow */
static int control_flow(int input)
{
    int total=0;
    if (input<0) total=-input;
    else if (input==0) total=10;
    else total=input;
    switch (input) {
        case 0: total++; break;
        case 1: case 2: total+=2; break;
        default: total+=3; break;
    }
    for (int k=0; k<3; ++k) total+=k;
    int k=0; while (k<2) total+=k++;
    do { --total; } while (total>1000);
    for (int j=0; j<5; ++j) {
        if (j==1) continue;
        if (j==4) break;
        total+=j;
    }
    if (total<0) goto cleanup;
    total++;
cleanup:
    return total;
}

/* 8. Dynamic allocation */
static int memory_demo(void)
{
    size_t n=4;
    int *items=malloc(n*sizeof *items);
    if (!items) return -1;
    for (size_t k=0; k<n; ++k) items[k]=(int)k;
    int *grown=realloc(items,8*sizeof *items);
    if (!grown) { free(items); return -1; }
    items=grown;
    for (size_t k=4; k<8; ++k) items[k]=(int)k;
    int result=items[7];
    free(items); items=NULL;
    return result;
}

/* 9. Scope, linkage, storage classes, thread-local storage */
static void storage_demo(void)
{
    auto int automatic_object=1;
    register int register_hint=2;
    static int persistent_local=0;
    extern int external_linkage;
    ++persistent_local;
    automatic_object += register_hint + external_linkage;
    (void)automatic_object;
}
static _Thread_local int thread_local_counter;

/* 10. C11: atomics, _Generic, assertions, alignment, static assertions */
static _Atomic unsigned atomic_counter;
#define SC_TYPE_NAME(x) _Generic((x), int:"int", long:"long", float:"float", \
                                  double:"double", default:"other")
_Static_assert(CHAR_BIT==8, "expects 8-bit bytes");
_Static_assert(sizeof(uint32_t)==4, "uint32_t must be 4 bytes");
typedef struct Aligned { _Alignas(16) unsigned char bytes[16]; } Aligned;
static int c11_demo(void)
{
    atomic_fetch_add(&atomic_counter,1);
    ++thread_local_counter;
    int value=12;
    const char *name=SC_TYPE_NAME(value);
    Aligned data={{0}};
    assert(value==12);
    return (int)atomic_counter + thread_local_counter + (int)strlen(name) + data.bytes[0];
}

/* 11. Non-local jumps and errno-based errors */
static jmp_buf jump_buffer;
static int setjmp_demo(void)
{
    int code=setjmp(jump_buffer);
    if (code==0) return 0;
    return code;
}
static int errno_demo(void)
{
    errno=0; char *end=NULL;
    long value=strtol("123",&end,10);
    if (errno || !end || *end!='\0') return -1;
    return (int)value;
}

/* 12. Standard library: I/O, files, sorting, math, time */
static int compare_ints(const void *a, const void *b)
{
    int x=*(const int *)a, y=*(const int *)b;
    return (x>y)-(x<y);
}
static int library_demo(void)
{
    char text[32];
    (void)snprintf(text,sizeof text,"value=%d",42);
    printf("%s\n",text);
    /* FILE *file=fopen("example.txt","w"); if(file){ fputs("hi\n",file); fclose(file); } */
    int values[]={4,1,3,2};
    qsort(values,SC_COUNT(values),sizeof values[0],compare_ints);
    int key=3;
    int *found=bsearch(&key,values,SC_COUNT(values),sizeof values[0],compare_ints);
    double result=sqrt(81.0)+sin(0.5)+cos(0.5)+pow(2.0,3.0);
    time_t now=time(NULL); (void)now;
    return (found ? *found : 0)+(int)result;
}

/* 13. Optional/less common features */
static int vla_demo(size_t n)
{
#if defined(__STDC_NO_VLA__)
    (void)n; return 0;
#else
    if (!n || n>128) return 0;
    int values[n];
    for (size_t k=0; k<n; ++k) values[k]=(int)k;
    return values[n-1];
#endif
}
static double complex_demo(void)
{
    double complex z=1.0+2.0*I;
    return creal(z)+cimag(z);
}

/*
 * Further C topics to account for in a language specification:
 * - Integer promotions, usual arithmetic conversions, casts, enum conversions.
 * - Undefined, unspecified, and implementation-defined behavior.
 * - Effective type, object representation, strict aliasing, alignment, padding.
 * - Incomplete types, opaque structs, anonymous structs/unions (C11).
 * - Flexible array members, designated initializers, compound literals.
 * - Hexadecimal floats, suffixes, escape sequences, adjacent string literals.
 * - Function-like/object-like/variadic macros, token pasting, stringification.
 * - Translation units, headers, declarations/definitions, tentative definitions,
 *   internal/external linkage, symbol visibility and linker behavior.
 * - Signals, locale, multibyte and wide-character APIs, atomics/memory ordering.
 * - setjmp/longjmp, atexit, qsort/bsearch, file positioning and binary I/O.
 * - C extensions (not ISO C): typeof, statement expressions, attributes,
 *   inline assembly, vector types, packed structs, compiler intrinsics.
 * - Platform APIs: threads, sockets, dynamic libraries, system calls.
 */

int main(void)
{
    int result=0;
    result += operators(7,3) + pointer_demo() + aggregate_demo();
    result += add(2,3) + (int)factorial(5) + calculate(add,4,5);
    result += square(6) + sum_variadic(3,1,2,3);
    result += control_flow(4) + memory_demo() + c11_demo();
    result += errno_demo() + library_demo() + vla_demo(4) + (int)complex_demo();
    int callback_values[]={1,2,3};
    apply(callback_values,SC_COUNT(callback_values),increment);
    result += callback_values[0];
    storage_demo(); (void)setjmp_demo();

    /* Keep representative declarations visible to a compiler/editor. */
    (void)c; (void)sc; (void)uc; (void)s; (void)us; (void)i; (void)ui;
    (void)l; (void)ul; (void)ll; (void)ull; (void)f; (void)d; (void)ld;
    (void)boolean; (void)i8; (void)u8; (void)i16; (void)u16; (void)i32;
    (void)u32; (void)i64; (void)u64; (void)size_value; (void)difference;
    (void)iptr; (void)uptr; (void)constant; (void)signal_flag;
    (void)restricted_pointer; (void)internal_linkage; (void)fixed_array;
    (void)zero_array; (void)matrix; (void)words; (void)mutable_string;
    (void)string_literal; (void)SC_C11; (void)SC_CONFIG; (void)SC_STR(SC_VERSION);
    (void)SC_CAT(super_,c);
    printf("Super C playground result: %d\n",result);
    return EXIT_SUCCESS;
}
