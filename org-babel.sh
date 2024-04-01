#! /bin/bash
# Execute org-babel block codes in a file.

emacs --batch -l ob -l ob-shell -l ob-python --eval "
(let ((org-confirm-babel-evaluate nil))
      (dolist (file command-line-args-left)
        (with-current-buffer (find-file-noselect file)
          (org-babel-execute-buffer)
          (save-buffer))))
  " $*
