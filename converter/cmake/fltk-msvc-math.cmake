# FLTK 1.4.5 defines copysign() and rint() for every MSVC in FL/math.h. Recent MSVC (Visual Studio 2026)
# treats copysign as an intrinsic and refuses the definition (error C2169). MSVC has had both functions
# in <math.h> since Visual Studio 2013, so the patch skips FLTK's versions there. Run once in the FLTK
# source folder by FetchContent; running it again changes nothing.
set(f FL/math.h)
file(READ ${f} s)
set(old "#  if (defined(_WIN32) || defined(CRAY)) && !defined(__MINGW32__)\n")
set(new "#  if (defined(_WIN32) || defined(CRAY)) && !defined(__MINGW32__) && !(defined(_MSC_VER) && _MSC_VER >= 1800)\n")
string(FIND "${s}" "${new}" done)
if(done EQUAL -1)
  string(FIND "${s}" "${old}" at)
  if(at EQUAL -1)
    message(FATAL_ERROR "FL/math.h is not the expected FLTK 1.4.5 file")
  endif()
  string(REPLACE "${old}" "${new}" s "${s}")
  file(WRITE ${f} "${s}")
endif()
