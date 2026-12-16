/* jetfix: proxy for msjetoledb40.dll (Jet 4.0 OLE DB provider).
   Wine's WoW64 hands non-large-address-aware 32-bit apps memory above 2 GB, which never
   happens on Windows. Jet 4.0 grows its buffers on demand inside an exception handler that
   only works for addresses below 2 GB, so wide rows crash with an access violation.
   On load we reserve all free address space in 0x80000000-0xFFFE0000 (PAGE_NOACCESS, never
   committed), so every later allocation lands below 2 GB, exactly like on real Windows.
   All exports are forwarded to the original DLL (msjetoledb40_orig.dll). */
#include <windows.h>
static void reserve_high(void){
    ULONG_PTR a = 0x80000000UL, end = 0xFFFE0000UL;
    while (a < end) {
        SIZE_T sz = 0x10000000UL; int ok = 0;
        if (a + sz > end || a + sz < a) sz = end - a;
        while (sz >= 0x10000UL) {
            if (VirtualAlloc((LPVOID)a, sz, MEM_RESERVE, PAGE_NOACCESS)) { a += sz; ok = 1; break; }
            sz >>= 1;
        }
        if (!ok) a += 0x10000UL;
    }
}
BOOL WINAPI DllMain(HINSTANCE h, DWORD r, LPVOID p){
    if (r == DLL_PROCESS_ATTACH) { DisableThreadLibraryCalls(h); reserve_high(); }
    return TRUE;
}
