/* Linker script for tz8raw.S: where each hook and the new code go in the camera.
   Also gives the addresses of the original firmware functions the new code calls.
   Address in the camera = offset in the decoded image + 0x778FBA00. */
D_FLUSH   = 0x778FBA00 + 0x2FF60;
D_RTAKE = 0x778FBA00 + 0x2FFB6;
D_RRELEASE = 0x778FBA00 + 0x2FFBE;
D_RCONF   = 0x778FBA00 + 0x2FFC6;
D_RSTEP  = 0x778FBA00 + 0x2FFED;
D_RRESET = 0x778FBA00 + 0x2FFA4;
D_CTAKE = 0x778FBA00 + 0x2ED08;
D_CRELEASE = 0x778FBA00 + 0x2ED1B;
D_CPREP   = 0x778FBA00 + 0x2ED30;
D_CSTART  = 0x778FBA00 + 0x2EDB9;
D_CSTATUS  = 0x778FBA00 + 0x348BE;
D_CSTOP  = 0x778FBA00 + 0x2EE31;
F_START    = 0x778FBA00 + 0x3F17A;
ORIG = 0x7792BAB3;
F_NAME     = 0x77A08B57;
F_PARSE = 0x779255DA;
F_OPEN     = 0x7792674C;
F_WRITE   = 0x779269E9;
F_CLOSE   = 0x779268C2;
SECTIONS {
  .hook3  0x77B0AE05 : { *(.hook3) }
  .hook4  0x77B0B1A0 : { *(.hook4) }
  .hook5  0x779FD60F : { *(.hook5) }
  .hook6  0x77B0C7C6 : { *(.hook6) }
  .hook7  0x779F2B41 : { *(.hook7) }
  .hook11 0x77934D85 : { *(.hook11) }
  .newcode 0x77C11240 : { *(.newcode) }
}
RETURN_ADDR = 0x77934D8D;
F_ALLOC  = 0x77A8EA82;
F_FREE   = 0x77A8EA90;
F_COUNT    = 0x77A8EA9E;
