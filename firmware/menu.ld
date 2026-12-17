/* Linker script for menu.S. Address in the camera = offset in the decoded image + 0x778FBA00. */
SECTIONS {
  .hook1    0x779A6DB9 : { *(.hook1) }
  .hook2    0x779A61B2 : { *(.hook2) }
  .menucode 0x77C11200 : { *(.menucode) }
}
