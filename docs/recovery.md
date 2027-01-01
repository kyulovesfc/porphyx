PORPHYX RECOVERY (works offline)
Read again with: porphyx recovery   (or: less ~/porphyx/docs/recovery.md)

1. THE DESKTOP DOES NOT START, BUT THE MACHINE BOOTS
   Press Ctrl+Alt+F3, log in and run:
       porphyx doctor
   If it reports failures, go to step 2.

2. GO BACK TO A SNAPSHOT
   Reboot. If the boot menu does not show, hold Space while the machine starts.
   Pick a "Snapshot #N" entry from before the problem. "Clean install" is the
   oldest safe point. A snapshot runs in RAM: nothing you change in / is kept.
   Check that it works, then make it permanent:
       porphyx rollback
   Type YES, reboot and pick "Porphyx".

3. ONLY THE KERNEL FAILS
   Pick the LTS entry in the boot menu.

AFTER A ROLLBACK
   /home is not touched. The broken system is kept as @.broken-<date>.
   If an update caused the problem, do not run porphyx update again until it
   is fixed, or you will install the same packages again.

IF NO ENTRY BOOTS
   Boot the Porphyx USB installer and ask for help before formatting anything.
   Your files are in the @home subvolume.
