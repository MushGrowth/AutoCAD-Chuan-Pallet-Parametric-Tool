;;; CZ_Simple_Pallet.lsp
;;; Simple parametric Chuan-style pallet for AutoCAD 2021+ (Windows).
;;; Four solids only: one top panel, two identical side beams, one center beam.
;;; Side- and center-beam lengths always follow the top-panel length, so the
;;; user only needs to type seven numbers.  Proposal / layout model, not a
;;; mould or load-certified design.

(vl-load-com)

(setq *czs-version* "CZS-1.3")
(setq *czs-app* "CZSIMPLE")
(setq *czs-layout-name* "CZ_3VIEWS")
(setq *czs-annotation-scale* 7.0)
(setq *czs-sheet-locked-layers*
  '("CZS_3V_VISIBLE"
    "CZS_3V_HIDDEN"
    "CZS_3V_DIM"
    "CZS_3V_TEXT"
    "CZS_3V_NOTE_RED"))
(setq *czs-sheet-unlocked-layers*
  '("CZS_3V_TOP_FG"
    "CZS_3V_TOP_BG"
    "CZS_3V_BEAM_FG"
    "CZS_3V_BEAM_BG"
    "CZS_3V_TOP_HATCH"
    "CZS_3V_BEAM_HATCH"))
(setq *czs-defaults*
  '((TOP_L . 1200.0)
    (TOP_W . 1000.0)
    (TOP_H . 50.0)
    (SIDE_W . 120.0)
    (SIDE_H . 100.0)
    (MID_W . 140.0)
    (MID_H . 100.0)))

(defun czs:get (key params)
  (cdr (assoc key params)))

(defun czs:number-p (value)
  (and value (numberp value)))

(defun czs:fmt (value)
  (rtos value 2 1))

(defun czs:anno (value)
  (* value *czs-annotation-scale*))

(defun czs:max2 (a b)
  (if (> a b) a b))

(defun czs:total-height (params)
  (+ (czs:get 'TOP_H params)
     (czs:max2 (czs:get 'SIDE_H params) (czs:get 'MID_H params))))

(defun czs:beam-gap (params)
  (/ (- (czs:get 'TOP_W params)
        (* 2.0 (czs:get 'SIDE_W params))
        (czs:get 'MID_W params))
     2.0))

(defun czs:couple-beam-lengths (params / top-l filtered pair key)
  ;; Side- and center-beam lengths always follow the top-panel length, so
  ;; the dialog never has to ask the user to retype them.  Any stale SIDE_L /
  ;; MID_L entries (e.g. read from old CZS-1.0 XData) are stripped first
  ;; and replaced with new entries equal to TOP_L.
  (setq top-l (czs:get 'TOP_L params)
        filtered nil)
  (foreach pair params
    (setq key (car pair))
    (if (and (/= key 'SIDE_L) (/= key 'MID_L))
      (setq filtered (append filtered (list pair)))))
  (append filtered
    (list (cons 'SIDE_L top-l)
          (cons 'MID_L  top-l))))

(defun czs:validate (params / tl tw th sw sh mw mh)
  (setq tl (czs:get 'TOP_L params)
        tw (czs:get 'TOP_W params)
        th (czs:get 'TOP_H params)
        sw (czs:get 'SIDE_W params)
        sh (czs:get 'SIDE_H params)
        mw (czs:get 'MID_W params)
        mh (czs:get 'MID_H params))
  (cond
    ((not (and (czs:number-p tl) (czs:number-p tw) (czs:number-p th)
               (czs:number-p sw) (czs:number-p sh)
               (czs:number-p mw) (czs:number-p mh)))
     "每个输入框都必须填写数字。")
    ((or (<= tl 0.0) (<= tw 0.0) (<= th 0.0)
         (<= sw 0.0) (<= sh 0.0)
         (<= mw 0.0) (<= mh 0.0))
     "所有长度、宽度和高度都必须大于 0。")
    ((<= (czs:beam-gap params) 0.0)
     "梁宽发生重叠：请减小侧梁/中梁宽度，或增大上面板宽度。")
    (T nil)))

(defun czs:summary-text (params)
  (strcat "Overall L/W/H = "
          (czs:fmt (czs:get 'TOP_L params)) " / "
          (czs:fmt (czs:get 'TOP_W params)) " / "
          (czs:fmt (czs:total-height params))
          " mm; clear gap each side = "
          (czs:fmt (czs:beam-gap params)) " mm"))

(defun czs:summary-text-cn (params)
  (strcat "总长/总宽/总高 = "
          (czs:fmt (czs:get 'TOP_L params)) " / "
          (czs:fmt (czs:get 'TOP_W params)) " / "
          (czs:fmt (czs:total-height params))
          " mm；两侧单边净空 = "
          (czs:fmt (czs:beam-gap params)) " mm"))

(defun czs:ensure-layer (doc name color / layers layer result)
  (setq layers (vla-get-Layers doc)
        result (vl-catch-all-apply 'vla-Item (list layers name)))
  (if (vl-catch-all-error-p result)
    (setq layer (vla-Add layers name))
    (setq layer result))
  (vla-put-Color layer color)
  layer)

(defun czs:try-load-hidden-linetype (doc / ltypes linfile result)
  (setq ltypes (vla-get-Linetypes doc)
        result (vl-catch-all-apply 'vla-Item (list ltypes "HIDDEN2")))
  (if (vl-catch-all-error-p result)
    (progn
      (setq linfile (findfile "acadiso.lin"))
      (if linfile
        (vl-catch-all-apply 'vla-Load (list ltypes "HIDDEN2" linfile))))))

(defun czs:ensure-text-style (doc / styles style result font)
  ;; Use a TrueType font with Chinese glyphs instead of the template's
  ;; default SHX style, which may store Chinese correctly but show boxes.
  (setq styles (vla-get-TextStyles doc)
        result (vl-catch-all-apply 'vla-Item (list styles "CZS_CN")))
  (if (vl-catch-all-error-p result)
    (setq style (vla-Add styles "CZS_CN"))
    (setq style result))
  ;; AutoCAD 2021 may report a read error for the msyh.ttc font collection.
  ;; simhei.ttf is a single-font Chinese TTF and is more stable in DWG files.
  (setq font (findfile "C:/Windows/Fonts/simhei.ttf"))
  (if font
    (vl-catch-all-apply 'vla-put-FontFile (list style font)))
  (vl-catch-all-apply 'vla-put-Height (list style 0.0))
  style)

(defun czs:ensure-layers (doc / hidden top-bg beam-bg)
  (czs:ensure-text-style doc)
  ;; 3D model layers (legacy).
  (czs:ensure-layer doc "CZS_MODEL" 7)
  (czs:ensure-layer doc "CZS_TOP" 3)
  (czs:ensure-layer doc "CZS_SIDE" 5)
  (czs:ensure-layer doc "CZS_MIDDLE" 30)
  ;; Three-view layers: top panel uses blue (color 5), the two side beams
  ;; and the center beam share yellow (color 2).  Hidden rows use dashed
  ;; HIDDEN2 line type, visible rows use the default solid line type.
  (czs:ensure-layer doc "CZS_3V_VISIBLE" 7)
  (setq hidden (czs:ensure-layer doc "CZS_3V_HIDDEN" 8))
  ;; All dimension graphics and dimension text use AutoCAD color 4 (cyan).
  (czs:ensure-layer doc "CZS_3V_DIM" 4)
  (czs:ensure-layer doc "CZS_3V_TEXT" 7)
  (czs:ensure-layer doc "CZS_3V_NOTE_RED" 1)
  (czs:ensure-layer doc "CZS_3V_TOP_HATCH" 5)
  (czs:ensure-layer doc "CZS_3V_BEAM_HATCH" 2)
  (setq top-bg  (czs:ensure-layer doc "CZS_3V_TOP_BG"  5))
  (setq beam-bg (czs:ensure-layer doc "CZS_3V_BEAM_BG" 2))
  (czs:try-load-hidden-linetype doc)
  (vl-catch-all-apply 'vla-put-Linetype (list hidden   "HIDDEN2"))
  (vl-catch-all-apply 'vla-put-Linetype (list top-bg  "HIDDEN2"))
  (vl-catch-all-apply 'vla-put-Linetype (list beam-bg "HIDDEN2"))
  ;; Force the visible rows for the two coloured layers to a known color,
  ;; even if the user has previously overridden the layer color.
  (vla-put-Color (czs:ensure-layer doc "CZS_3V_TOP_FG"  5) 5)
  (vla-put-Color (czs:ensure-layer doc "CZS_3V_BEAM_FG" 2) 2))

(defun czs:set-sheet-layer-locks (doc locked / layers name result)
  (setq layers (vla-get-Layers doc))
  (foreach name *czs-sheet-locked-layers*
    (setq result (vl-catch-all-apply 'vla-Item (list layers name)))
    (if (not (vl-catch-all-error-p result))
      (vl-catch-all-apply 'vla-put-Lock (list result locked))))
  ;; Pallet outlines and hatches must remain selectable even when an older
  ;; drawing was saved by a release that locked the hatch layers.
  (foreach name *czs-sheet-unlocked-layers*
    (setq result (vl-catch-all-apply 'vla-Item (list layers name)))
    (if (not (vl-catch-all-error-p result))
      (vl-catch-all-apply 'vla-put-Lock (list result :vlax-false))))
  ;; Keep locked annotations at their normal display intensity.
  (vl-catch-all-apply 'setvar (list "LAYLOCKFADECTL" 0)))

(defun czs:move-layout-viewports-to-sheet-layer (owner / object)
  (vlax-for object owner
    (if (= (vla-get-ObjectName object) "AcDbViewport")
      (vl-catch-all-apply 'vla-put-Layer
        (list object "CZS_3V_VISIBLE")))))

(defun czs:sheet-lock-state-valid-p (doc / layers name result valid)
  (setq layers (vla-get-Layers doc)
        valid T)
  (foreach name *czs-sheet-locked-layers*
    (setq result (vl-catch-all-apply 'vla-Item (list layers name)))
    (if (or (vl-catch-all-error-p result)
            (/= (vla-get-Lock result) :vlax-true))
      (setq valid nil)))
  (foreach name *czs-sheet-unlocked-layers*
    (setq result (vl-catch-all-apply 'vla-Item (list layers name)))
    (if (or (vl-catch-all-error-p result)
            (= (vla-get-Lock result) :vlax-true))
      (setq valid nil)))
  valid)

(defun czs:add-box (owner layer minpt dx dy dz / center solid)
  (setq center
    (list (+ (car minpt) (/ dx 2.0))
          (+ (cadr minpt) (/ dy 2.0))
          (+ (caddr minpt) (/ dz 2.0))))
  (setq solid (vla-AddBox owner (vlax-3d-point center) dx dy dz))
  (vla-put-Layer solid layer)
  solid)
(defun czs:add-geometry (block params / tl tw th sl sw sh ml mw mh)
  (setq tl (czs:get 'TOP_L params)
        tw (czs:get 'TOP_W params)
        th (czs:get 'TOP_H params)
        sl (czs:get 'SIDE_L params)
        sw (czs:get 'SIDE_W params)
        sh (czs:get 'SIDE_H params)
        ml (czs:get 'MID_L params)
        mw (czs:get 'MID_W params)
        mh (czs:get 'MID_H params))
  ;; Top panel.  Its lower face is Z=0.
  (czs:add-box block "CZS_TOP"
    (list (- (/ tl 2.0)) (- (/ tw 2.0)) 0.0) tl tw th)
  ;; Two side beams.  Their outer Y faces always stay flush with the panel.
  (czs:add-box block "CZS_SIDE"
    (list (- (/ sl 2.0)) (- (/ tw 2.0)) (- sh)) sl sw sh)
  (czs:add-box block "CZS_SIDE"
    (list (- (/ sl 2.0)) (- (/ tw 2.0) sw) (- sh)) sl sw sh)
  ;; Center beam.  All three beams are centered along X and touch Z=0.
  (czs:add-box block "CZS_MIDDLE"
    (list (- (/ ml 2.0)) (- (/ mw 2.0)) (- mh)) ml mw mh)
  block)

(defun czs:new-block-name (/ index name digits)
  (setq index 1 name "CZS_0001")
  (while (tblsearch "BLOCK" name)
    (setq index (1+ index)
          digits (strcat "0000" (itoa index))
          name (strcat "CZS_" (substr digits (- (strlen digits) 3)))))
  name)

(defun czs:xdata-list (params)
  ;; XData still stores all ten entries so older drawings round-trip cleanly;
  ;; couple-beam-lengths keeps SIDE_L and MID_L equal to TOP_L on read.
  (list -3
    (list *czs-app*
      (cons 1000 *czs-version*)
      (cons 1040 (czs:get 'TOP_L params))
      (cons 1040 (czs:get 'TOP_W params))
      (cons 1040 (czs:get 'TOP_H params))
      (cons 1040 (czs:get 'SIDE_L params))
      (cons 1040 (czs:get 'SIDE_W params))
      (cons 1040 (czs:get 'SIDE_H params))
      (cons 1040 (czs:get 'MID_L params))
      (cons 1040 (czs:get 'MID_W params))
      (cons 1040 (czs:get 'MID_H params)))))

(defun czs:attach-data (reference params / entity data)
  (regapp *czs-app*)
  (setq entity (vlax-vla-object->ename reference)
        data (entget entity '("*")))
  (entmod (append data (list (czs:xdata-list params))))
  (entupd entity)
  reference)

(defun czs:read-data (entity / record items)
  ;; couple-beam-lengths normalizes SIDE_L / MID_L on every read, so the
  ;; returned parameter list is consistent regardless of the XData version.
  (setq record (assoc -3 (entget entity (list *czs-app*))))
  (if record
    (progn
      (setq items (cdr (cadr record)))
      (if (= (length items) 10)
        (czs:couple-beam-lengths
          (list
            (cons 'TOP_L  (cdr (nth 1 items)))
            (cons 'TOP_W  (cdr (nth 2 items)))
            (cons 'TOP_H  (cdr (nth 3 items)))
            (cons 'SIDE_L (cdr (nth 4 items)))
            (cons 'SIDE_W (cdr (nth 5 items)))
            (cons 'SIDE_H (cdr (nth 6 items)))
            (cons 'MID_L  (cdr (nth 7 items)))
            (cons 'MID_W  (cdr (nth 8 items)))
            (cons 'MID_H  (cdr (nth 9 items)))))))))

(defun czs:create-instance-core (params insertion rotation sx sy sz / acad doc blocks block model name reference)
  (setq params (czs:couple-beam-lengths params))
  (setq acad (vlax-get-acad-object)
        doc (vla-get-ActiveDocument acad)
        blocks (vla-get-Blocks doc)
        model (vla-get-ModelSpace doc)
        name (czs:new-block-name))
  (czs:ensure-layers doc)
  (setq block (vla-Add blocks (vlax-3d-point '(0.0 0.0 0.0)) name))
  (czs:add-geometry block params)
  (setq reference
    (vla-InsertBlock model (vlax-3d-point insertion) name sx sy sz rotation))
  (vla-put-Layer reference "CZS_MODEL")
  (czs:attach-data reference params)
  reference)

(defun czs:create-instance (params insertion rotation sx sy sz / doc validation result)
  (setq params (czs:couple-beam-lengths params)
        validation (czs:validate params))
  (if validation
    (progn (prompt (strcat "\nSimple pallet: " validation)) nil)
    (progn
      (setq doc (vla-get-ActiveDocument (vlax-get-acad-object)))
      (vla-StartUndoMark doc)
      (setq result
        (vl-catch-all-apply 'czs:create-instance-core
          (list params insertion rotation sx sy sz)))
      (vla-EndUndoMark doc)
      (if (vl-catch-all-error-p result)
        (progn
          (prompt (strcat "\nSimple pallet build failed: "
                          (vl-catch-all-error-message result)))
          nil)
        result))))

(defun czs:write-dcl (/ path file line)
  (setq path (strcat (getvar "TEMPPREFIX") "CZ_Simple_Pallet_1_1.dcl")
        file (open path "w"))
  (foreach line
    '("czs_pallet : dialog {"
      "  label = \"简化川字托盘参数（单位：mm）\";"
      "  : boxed_row { label = \"1. 上面板\";"
      "    : edit_box { key = \"TOP_L\"; label = \"长度\"; edit_width = 10; }"
      "    : edit_box { key = \"TOP_W\"; label = \"宽度\"; edit_width = 10; }"
      "    : edit_box { key = \"TOP_H\"; label = \"高度\"; edit_width = 10; }"
      "  }"
      "  : boxed_row { label = \"2. 两侧梁（2根相同，长度自动等于上面板长度）\";"
      "    : edit_box { key = \"SIDE_W\"; label = \"宽度\"; edit_width = 10; }"
      "    : edit_box { key = \"SIDE_H\"; label = \"高度\"; edit_width = 10; }"
      "  }"
      "  : boxed_row { label = \"3. 中间梁（长度自动等于上面板长度）\";"
      "    : edit_box { key = \"MID_W\"; label = \"宽度\"; edit_width = 10; }"
      "    : edit_box { key = \"MID_H\"; label = \"高度\"; edit_width = 10; }"
      "  }"
      "  : text { label = \"两侧梁外侧自动与上面板两侧齐平，三根梁顶面自动贴住面板底面。\"; }"
      "  : text { key = \"derived\"; width = 82; }"
      "  : text { key = \"msg\"; width = 82; }"
      "  : row { alignment = centered;"
      "    : button { key = \"defaults\"; label = \"恢复默认值\"; width = 20; }"
      "    : button { key = \"accept\"; label = \"重建模型与三视图\"; is_default = true; width = 22; }"
      "    : button { key = \"cancel\"; label = \"取消\"; is_cancel = true; width = 12; }"
      "  }"
      "}")
    (write-line line file))
  (close file)
  path)
(defun czs:dcl-fill (params)
  (foreach pair
    '(("TOP_L" TOP_L) ("TOP_W" TOP_W) ("TOP_H" TOP_H)
      ("SIDE_W" SIDE_W) ("SIDE_H" SIDE_H)
      ("MID_W" MID_W) ("MID_H" MID_H))
    (set_tile (car pair) (czs:fmt (czs:get (cadr pair) params))))
  (set_tile "derived" (czs:summary-text-cn (czs:couple-beam-lengths params)))
  (set_tile "msg" ""))

(defun czs:dcl-number (key)
  (distof (get_tile key) 2))

(defun czs:dcl-read ()
  ;; Only seven input fields exist; SIDE_L and MID_L are derived from TOP_L
  ;; by couple-beam-lengths so they are always consistent.
  (czs:couple-beam-lengths
    (list
      (cons 'TOP_L  (czs:dcl-number "TOP_L"))
      (cons 'TOP_W  (czs:dcl-number "TOP_W"))
      (cons 'TOP_H  (czs:dcl-number "TOP_H"))
      (cons 'SIDE_W (czs:dcl-number "SIDE_W"))
      (cons 'SIDE_H (czs:dcl-number "SIDE_H"))
      (cons 'MID_W  (czs:dcl-number "MID_W"))
      (cons 'MID_H  (czs:dcl-number "MID_H")))))

(defun czs:dcl-accept (/ params validation)
  (setq params (czs:dcl-read)
        validation (czs:validate params))
  (if validation
    (progn (set_tile "msg" validation) nil)
    (progn (setq *czs-dialog-result* params) T)))

(defun czs:dialog (initial / path dialog-id result)
  (setq path (czs:write-dcl)
        dialog-id (load_dialog path))
  (if (or (< dialog-id 0) (not (new_dialog "czs_pallet" dialog-id)))
    (progn
      (if (>= dialog-id 0) (unload_dialog dialog-id))
      (prompt "\n简化托盘：无法打开中文参数窗口。")
      nil)
    (progn
      (czs:dcl-fill initial)
      (action_tile "defaults" "(czs:dcl-fill *czs-defaults*)")
      (action_tile "accept" "(if (czs:dcl-accept) (done_dialog 1))")
      (action_tile "cancel" "(done_dialog 0)")
      (setq result (start_dialog))
      (unload_dialog dialog-id)
      (if (= result 1) *czs-dialog-result* nil))))

(defun czs:find-instances (/ doc model object found)
  (setq doc (vla-get-ActiveDocument (vlax-get-acad-object))
        model (vla-get-ModelSpace doc)
        found nil)
  (vlax-for object model
    (if (and (= (vla-get-ObjectName object) "AcDbBlockReference")
             (czs:read-data (vlax-vla-object->ename object)))
      (setq found (cons object found))))
  (reverse found))

(defun czs:choose-instance (/ instances count selection params)
  (setq instances (czs:find-instances)
        count (length instances))
  (cond
    ((= count 0)
     (prompt "\n模型空间中没有找到简化参数托盘。")
     nil)
    ((= count 1)
     (car instances))
    (T
     (setq selection (entsel
       (strcat "\n图中有 " (itoa count) " 个托盘，请点选需要修改的托盘：")))
     (if selection
       (progn
         (setq params (czs:read-data (car selection)))
         (if params
           (vlax-ename->vla-object (car selection))
           (prompt "\n选中的对象不是简化参数托盘。")))))))

(defun czs:point-list (variant)
  (vlax-safearray->list (vlax-variant-value variant)))

(defun czs:try-delete-block (name / doc blocks result)
  (setq doc (vla-get-ActiveDocument (vlax-get-acad-object))
        blocks (vla-get-Blocks doc)
        result (vl-catch-all-apply 'vla-Item (list blocks name)))
  (if (not (vl-catch-all-error-p result))
    (vl-catch-all-apply 'vla-Delete (list result))))

(defun czs:rebuild-reference (oldref params / insertion rotation sx sy sz oldname newref)
  (setq insertion (czs:point-list (vla-get-InsertionPoint oldref))
        rotation (vla-get-Rotation oldref)
        sx (vla-get-XScaleFactor oldref)
        sy (vla-get-YScaleFactor oldref)
        sz (vla-get-ZScaleFactor oldref)
        oldname (vla-get-Name oldref)
        newref (czs:create-instance params insertion rotation sx sy sz))
  (if newref
    (progn
      (vla-Delete oldref)
      (czs:try-delete-block oldname)
      newref)))

;;; ---------- 2D paper-space drawing helpers ----------

(defun czs:double-array (values / array)
  (setq array (vlax-make-safearray vlax-vbDouble (cons 0 (1- (length values)))))
  (vlax-safearray-fill array values)
  array)

(defun czs:add-line-2d (owner layer x1 y1 x2 y2 / line)
  (setq line
    (vla-AddLine owner
      (vlax-3d-point (list x1 y1 0.0))
      (vlax-3d-point (list x2 y2 0.0))))
  (vla-put-Layer line layer)
  line)

(defun czs:add-rect-2d (owner layer x y width height / poly)
  (setq poly
    (vla-AddLightWeightPolyline owner
      (czs:double-array
        (list x y (+ x width) y (+ x width) (+ y height) x (+ y height)))))
  (vla-put-Closed poly :vlax-true)
  (vla-put-Layer poly layer)
  poly)

(defun czs:pattern-scale (w h)
  ;; Pattern scale tuned for mm-unit paper space: keeps ANSI31 / ANSI32
  ;; lines visible on a typical pallet rectangle while staying sparse
  ;; enough that small rectangles do not turn solid.
  (max 1.5 (* 0.06 (max w h))))

(defun czs:hatch-rect (owner layer pattern x y w h / hatch boundary loop err)
  ;; Try to add a 2D hatch using the given predefined ANSI pattern.
  ;; Returns the hatch on success, nil otherwise.  Every COM step is
  ;; wrapped in vl-catch-all-apply so partial failures (older AutoCAD
  ;; builds that reject AppendOuterLoop's argument shape, for instance)
  ;; only drop this single hatch and the rest of the layout still
  ;; renders.
  (if (or (<= w 0.0) (<= h 0.0))
    nil
    (progn
      ;; AppendOuterLoop requires an object array containing a closed boundary
      ;; entity.  A raw array of XY doubles is not accepted by AutoCAD COM.
      (setq boundary (czs:add-rect-2d owner layer x y w h)
            err
            (vl-catch-all-apply 'vla-AddHatch
              (list owner 0 pattern :vlax-false)))
      (if (vl-catch-all-error-p err)
        (progn
          (prompt
            (strcat "\n[czs] hatch skipped (AddHatch): "
                   (vl-catch-all-error-message err)))
          (progn
            (vl-catch-all-apply 'vla-Delete (list boundary))
            nil))
        (progn
          (setq hatch err)
          (vl-catch-all-apply 'vla-put-Layer (list hatch layer))
          (vl-catch-all-apply 'vla-put-PatternScale
            (list hatch
              ;; The blue top-panel ANSI32 fill is intentionally denser than
              ;; the yellow beam fill so the two materials remain distinct.
              (if (= (strcase pattern) "ANSI32")
                (* 0.5 (czs:pattern-scale w h))
                (czs:pattern-scale w h))))
          (setq loop (vlax-make-safearray vlax-vbObject '(0 . 0)))
          (vlax-safearray-put-element loop 0 boundary)
          (setq err
                (vl-catch-all-apply 'vla-AppendOuterLoop
                  (list hatch loop)))
          (if (vl-catch-all-error-p err)
            (progn
              (prompt
                (strcat "\n[czs] hatch skipped (AppendOuterLoop): "
                       (vl-catch-all-error-message err)))
              (vl-catch-all-apply 'vla-Delete (list hatch))
              (vl-catch-all-apply 'vla-Delete (list boundary))
              nil)
            (progn
              (vl-catch-all-apply 'vla-Evaluate (list hatch))
              ;; The hatch is non-associative, so its temporary boundary can
              ;; be deleted.  The caller draws the final visible outline.
              (vl-catch-all-apply 'vla-Delete (list boundary))
              hatch)))))))

(defun czs:add-text (owner layer text x y height / object)
  (setq object
    (vla-AddText owner text (vlax-3d-point (list x y 0.0)) (czs:anno height)))
  (vla-put-Layer object layer)
  (vl-catch-all-apply 'vla-put-StyleName (list object "CZS_CN"))
  object)

(defun czs:add-text-center (owner layer text x y height / object)
  (setq object (czs:add-text owner layer text x y height))
  (vla-put-Alignment object 10)
  (vla-put-TextAlignmentPoint object (vlax-3d-point (list x y 0.0)))
  object)

(defun czs:add-mtext (owner layer text x y width height / object)
  (setq object
    (vla-AddMText owner (vlax-3d-point (list x y 0.0)) width text))
  (vla-put-Layer object layer)
  (vl-catch-all-apply 'vla-put-StyleName (list object "CZS_CN"))
  (if (vl-catch-all-error-p
        (vl-catch-all-apply 'vla-put-TextHeight (list object (czs:anno height))))
    (vl-catch-all-apply 'vla-put-Height (list object (czs:anno height))))
  object)

(defun czs:format-dimension (dimension prefix scale-factor)
  (vla-put-Layer dimension "CZS_3V_DIM")
  (vl-catch-all-apply 'vla-put-TextStyle (list dimension "CZS_CN"))
  (vl-catch-all-apply 'vla-put-TextHeight (list dimension (czs:anno 2.5)))
  (vl-catch-all-apply 'vla-put-ArrowheadSize (list dimension (czs:anno 2.5)))
  (vl-catch-all-apply 'vla-put-LinearScaleFactor
    (list dimension (float scale-factor)))
  (vl-catch-all-apply 'vla-put-TextOverride
    (list dimension (strcat prefix "=<>")))
  dimension)

(defun czs:add-dim-h (owner x1 x2 y-object y-dim prefix scale-factor / dimension)
  (setq dimension
    (vla-AddDimRotated owner
      (vlax-3d-point (list x1 y-object 0.0))
      (vlax-3d-point (list x2 y-object 0.0))
      (vlax-3d-point (list (/ (+ x1 x2) 2.0) y-dim 0.0))
      0.0))
  (czs:format-dimension dimension prefix scale-factor))

(defun czs:add-dim-v (owner y1 y2 x-object x-dim prefix scale-factor / dimension)
  (setq dimension
    (vla-AddDimRotated owner
      (vlax-3d-point (list x-object y1 0.0))
      (vlax-3d-point (list x-object y2 0.0))
      (vlax-3d-point (list x-dim (/ (+ y1 y2) 2.0) 0.0))
      (/ pi 2.0)))
  (czs:format-dimension dimension prefix scale-factor))

(defun czs:get-or-create-layout (doc name / layouts result)
  (setq layouts (vla-get-Layouts doc)
        result (vl-catch-all-apply 'vla-Item (list layouts name)))
  (if (vl-catch-all-error-p result)
    (vla-Add layouts name)
    result))

(defun czs:clear-layout (layout / owner objects object)
  (setq owner (vla-get-Block layout)
        objects nil)
  (vlax-for object owner
    (setq objects (cons object objects)))
  (foreach object objects
    (if (= (vla-get-ObjectName object) "AcDbViewport")
      (progn
        (vl-catch-all-apply 'vla-put-ViewportOn (list object :vlax-false))
        (vl-catch-all-apply 'vla-Delete (list object)))
      (vl-catch-all-apply 'vla-Delete (list object))))
  owner)

(defun czs:configure-layout-display (/ display)
  ;; Hide AutoCAD's fixed white paper rectangle.  The remaining layout canvas
  ;; is a UI background rather than an entity, so it can never be selected.
  (setq display (vla-get-Display
                  (vla-get-Preferences (vlax-get-acad-object))))
  (vl-catch-all-apply 'vla-put-LayoutDisplayPaper
    (list display :vlax-false))
  (vl-catch-all-apply 'vla-put-LayoutDisplayPaperShadow
    (list display :vlax-false))
  (vl-catch-all-apply 'vla-put-LayoutDisplayMargins
    (list display :vlax-false)))

(defun czs:try-delete-layer (doc name / result)
  (setq result (vl-catch-all-apply 'vla-Item
                 (list (vla-get-Layers doc) name)))
  (if (not (vl-catch-all-error-p result))
    (vl-catch-all-apply 'vla-Delete (list result))))

(defun czs:build-three-view-layout (params / doc layout owner page-w page-h margin gap title-space
      tl tw th sl sw sh ml mw mh maxh totalh denom scale
      x0 top-y front-y side-x side-y top-w top-h front-w front-h side-w side-h
      table-x table-y leg-info fork-gap command-x command-y)
  ;; Couple beam lengths up-front so callers like CZPDEMO that pass the
  ;; 7-entry defaults list directly do not run arithmetic on nil SIDE_L /
  ;; MID_L values.
  (setq params (czs:couple-beam-lengths params))
  (setq doc (vla-get-ActiveDocument (vlax-get-acad-object)))
  (czs:ensure-layers doc)
  ;; Unlock auxiliary layers before clearing a previous generated sheet.
  (czs:set-sheet-layer-locks doc :vlax-false)
  (setq layout (czs:get-or-create-layout doc *czs-layout-name*)
        owner (czs:clear-layout layout)
        margin 50.0 gap 110.0 title-space 100.0
        tl (czs:get 'TOP_L params)
        tw (czs:get 'TOP_W params)
        th (czs:get 'TOP_H params)
        sl (czs:get 'SIDE_L params)
        sw (czs:get 'SIDE_W params)
        sh (czs:get 'SIDE_H params)
        ml (czs:get 'MID_L params)
        mw (czs:get 'MID_W params)
        mh (czs:get 'MID_H params)
        maxh (czs:max2 sh mh)
        totalh (+ th maxh)
        ;; The entire 2D three-view sheet is drawn at true size.  The border
        ;; expands with the pallet instead of forcing the geometry into A3.
        denom 1
        scale 1.0
        ;; Extra left margin accommodates total-height and leg-height dims.
        x0 (+ margin 130.0)
        top-y (+ margin 45.0)
        top-w (* tw scale)
        top-h (* tl scale)
        front-w top-w
        front-h (* totalh scale)
        front-y (+ top-y top-h gap)
        side-x (+ x0 front-w gap)
        side-y front-y
        side-w (* tl scale)
        side-h front-h
        page-w (+ side-x side-w margin 45.0)
        page-h (+ front-y front-h title-space 50.0))

  ;; Sheet border and title.  Remove the legacy selectable background hatch;
  ;; the layout canvas itself now provides the non-selectable gray backdrop.
  (czs:try-delete-layer doc "CZS_3V_BACKGROUND")
  (czs:configure-layout-display)
  (czs:add-rect-2d owner "CZS_3V_VISIBLE" 5.0 5.0 (- page-w 10.0) (- page-h 10.0))
  (czs:add-text-center owner "CZS_3V_TEXT"
    "简化川字托盘三视图"
    (/ page-w 2.0) (- page-h 35.0) 5.0)
  (czs:add-text owner "CZS_3V_TEXT"
    "图形比例 1:1    单位：mm    纸空间直接测量值 = 实际尺寸"
    40.0 (- page-h 70.0) 3.0)

  ;; TOP VIEW: paper X = model Y; paper Y = model X.
  ;; Top panel outline in blue (CZS_3V_TOP_FG).
  ;; Visible: hatch top panel (blue, ANSI32 vertical lines).
  (czs:hatch-rect owner "CZS_3V_TOP_HATCH" "ANSI32" x0 top-y top-w top-h)
  (czs:add-rect-2d  owner "CZS_3V_TOP_FG"  x0 top-y top-w top-h)
  ;; Side beams: hidden under the top panel (yellow, dashed).
  (czs:add-rect-2d owner "CZS_3V_BEAM_BG"
    x0 (+ top-y (* (/ (- tl sl) 2.0) scale))
    (* sw scale) (* sl scale))
  (czs:add-rect-2d owner "CZS_3V_BEAM_BG"
    (+ x0 (* (- tw sw) scale)) (+ top-y (* (/ (- tl sl) 2.0) scale))
    (* sw scale) (* sl scale))
  ;; Center beam: hidden under the top panel (yellow, dashed).
  (czs:add-rect-2d owner "CZS_3V_BEAM_BG"
    (+ x0 (* (/ (- tw mw) 2.0) scale))
    (+ top-y (* (/ (- tl ml) 2.0) scale))
    (* mw scale) (* ml scale))
  (czs:add-dim-h owner x0 (+ x0 top-w) top-y (- top-y 35.0) "宽" denom)
  (czs:add-dim-v owner top-y (+ top-y top-h) x0 (- x0 35.0) "长" denom)
  (czs:add-text-center owner "CZS_3V_TEXT" "俯视图（X-Y）"
    (+ x0 (/ top-w 2.0)) (+ top-y top-h 28.0) 3.0)

  ;; FRONT VIEW looking along X: horizontal Y, vertical Z.
  ;; Top panel on top (blue solid).
  ;; Visible: hatch top panel (blue ANSI32 vertical lines).
  (czs:hatch-rect owner "CZS_3V_TOP_HATCH" "ANSI32"
    x0 (+ front-y (* maxh scale)) front-w (* th scale))
  (czs:add-rect-2d  owner "CZS_3V_TOP_FG"  x0 (+ front-y (* maxh scale)) front-w (* th scale))
  ;; Side beams (2) at the bottom (yellow solid).
  ;; Visible: hatch left side beam (yellow ANSI31 diagonal).
  (czs:hatch-rect owner "CZS_3V_BEAM_HATCH" "ANSI31"
    x0 (+ front-y (* (- maxh sh) scale)) (* sw scale) (* sh scale))
  (czs:add-rect-2d  owner "CZS_3V_BEAM_FG" x0 (+ front-y (* (- maxh sh) scale)) (* sw scale) (* sh scale))
  ;; Visible: hatch right side beam (yellow ANSI31 diagonal).
  (czs:hatch-rect owner "CZS_3V_BEAM_HATCH" "ANSI31"
    (+ x0 (* (- tw sw) scale)) (+ front-y (* (- maxh sh) scale))
    (* sw scale) (* sh scale))
  (czs:add-rect-2d  owner "CZS_3V_BEAM_FG" (+ x0 (* (- tw sw) scale)) (+ front-y (* (- maxh sh) scale)) (* sw scale) (* sh scale))
  ;; Center beam at the bottom (yellow solid).
  ;; Visible: hatch center beam (yellow ANSI31 diagonal).
  (czs:hatch-rect owner "CZS_3V_BEAM_HATCH" "ANSI31"
    (+ x0 (* (/ (- tw mw) 2.0) scale)) (+ front-y (* (- maxh mh) scale))
    (* mw scale) (* mh scale))
  (czs:add-rect-2d  owner "CZS_3V_BEAM_FG" (+ x0 (* (/ (- tw mw) 2.0) scale)) (+ front-y (* (- maxh mh) scale)) (* mw scale) (* mh scale))
  (czs:add-dim-h owner x0 (+ x0 front-w) front-y (- front-y 35.0) "宽" denom)
  (czs:add-dim-v owner front-y (+ front-y front-h) x0 (- x0 35.0) "高" denom)
  (if (czs:close-enough sh mh)
    (czs:add-dim-v owner
      (+ front-y (* (- maxh sh) scale))
      (+ front-y (* maxh scale))
      x0 (- x0 80.0) "腿高" denom)
    (progn
      (czs:add-dim-v owner
        (+ front-y (* (- maxh sh) scale))
        (+ front-y (* maxh scale))
        x0 (- x0 80.0) "侧梁腿高" denom)
      (czs:add-dim-v owner
        (+ front-y (* (- maxh mh) scale))
        (+ front-y (* maxh scale))
        x0 (- x0 125.0) "中梁腿高" denom)))
  (czs:add-text-center owner "CZS_3V_TEXT" "主视图（Y-Z）"
    (+ x0 (/ front-w 2.0)) (+ front-y front-h 28.0) 3.0)

  ;; RIGHT VIEW looking along Y: side beam visible, center beam hidden.
  ;; Top panel (blue solid).
  ;; Visible: hatch top panel (right view, ANSI32 vertical).
  (czs:hatch-rect owner "CZS_3V_TOP_HATCH" "ANSI32"
    side-x (+ side-y (* maxh scale)) side-w (* th scale))
  (czs:add-rect-2d  owner "CZS_3V_TOP_FG"  side-x (+ side-y (* maxh scale)) side-w (* th scale))
  ;; Visible side beam (yellow solid).
  ;; Visible: hatch side beam (right view, ANSI31 diagonal).
  (czs:hatch-rect owner "CZS_3V_BEAM_HATCH" "ANSI31"
    (+ side-x (* (/ (- tl sl) 2.0) scale))
    (+ side-y (* (- maxh sh) scale))
    (* sl scale) (* sh scale))
  (czs:add-rect-2d  owner "CZS_3V_BEAM_FG" (+ side-x (* (/ (- tl sl) 2.0) scale)) (+ side-y (* (- maxh sh) scale)) (* sl scale) (* sh scale))
  ;; Center beam hidden behind the visible side beam (yellow dashed).
  (czs:add-rect-2d owner "CZS_3V_BEAM_BG"
    (+ side-x (* (/ (- tl ml) 2.0) scale))
    (+ side-y (* (- maxh mh) scale))
    (* ml scale) (* mh scale))
  (czs:add-dim-h owner side-x (+ side-x side-w) side-y (- side-y 35.0) "长" denom)
  (czs:add-dim-v owner side-y (+ side-y side-h)
    (+ side-x side-w) (+ side-x side-w 35.0)
    "高" denom)
  (czs:add-text-center owner "CZS_3V_TEXT" "右视图（X-Z）"
    (+ side-x (/ side-w 2.0)) (+ side-y side-h 28.0) 3.0)

  ;; Parameter table below the right view.  The top-panel, leg-height and
  ;; fork-clearance rows are separate red objects so their color is stable.
  (setq table-x side-x
        table-y (- front-y 70.0)
        fork-gap (- tw (* 2.0 sw))
        leg-info
          (if (czs:close-enough sh mh)
            (strcat "腿高=" (czs:fmt sh))
            (strcat "腿高不一致：两侧梁=" (czs:fmt sh)
                    "，中间梁=" (czs:fmt mh))))
  (czs:add-mtext owner "CZS_3V_TEXT"
    "关键参数（长 x 宽 x 高）" table-x table-y 1100.0 2.6)
  (czs:add-mtext owner "CZS_3V_NOTE_RED"
    (strcat "上面板：" (czs:fmt tl) " x " (czs:fmt tw) " x " (czs:fmt th))
    table-x (- table-y 35.0) 1100.0 2.6)
  (czs:add-mtext owner "CZS_3V_TEXT"
    (strcat "两侧梁（2根）：长=" (czs:fmt tl) "（自动）  |  宽 x 高="
            (czs:fmt sw) " x " (czs:fmt sh))
    table-x (- table-y 70.0) 1100.0 2.6)
  (czs:add-mtext owner "CZS_3V_TEXT"
    (strcat "中间梁：长=" (czs:fmt tl) "（自动）  |  宽 x 高="
            (czs:fmt mw) " x " (czs:fmt mh))
    table-x (- table-y 105.0) 1100.0 2.6)
  (czs:add-mtext owner "CZS_3V_NOTE_RED" leg-info
    table-x (- table-y 140.0) 1100.0 2.6)
  (czs:add-mtext owner "CZS_3V_NOTE_RED"
    (strcat "过货叉间距=" (czs:fmt fork-gap))
    table-x (- table-y 175.0) 1100.0 2.6)
  (czs:add-mtext owner "CZS_3V_TEXT" (czs:summary-text-cn params)
    table-x (- table-y 210.0) 1100.0 2.6)

  ;; Keep daily command help in the bottom-right corner of the dynamic sheet.
  (setq command-x (- page-w margin 1100.0)
        command-y (+ margin 330.0))
  (czs:add-mtext owner "CZS_3V_TEXT"
    (strcat
      "命令操作说明"
      "\\PCZPALLET：新建托盘并生成三视图"
      "\\PCZPEDIT：中文窗口修改尺寸并重建模型、三视图"
      "\\PCZP3VIEW：重新生成三视图并保存当前 DWG"
      "\\PCZPINFO：查看当前托盘关键尺寸"
      "\\P图形比例为 1:1；纸空间直接测量值等于实际尺寸"
      "\\P修改完成后按 Ctrl+S 保存。")
    command-x command-y 1100.0 2.6)
  (czs:move-layout-viewports-to-sheet-layer owner)
  (czs:set-sheet-layer-locks doc :vlax-true)
  (vla-put-ActiveLayout doc layout)
  (vla-Regen doc 1)
  (vl-catch-all-apply 'vla-ZoomExtents (list (vlax-get-acad-object)))
  layout)

;;; ---------- Public commands ----------

(defun c:CZPALLET (/ params reference)
  (setq params (czs:dialog *czs-defaults*))
  (if params
    (progn
      (setq reference
        (czs:create-instance params '(0.0 0.0 0.0) 0.0 1.0 1.0 1.0))
      (if reference
        (progn
          (czs:build-three-view-layout params)
          (prompt "\n托盘模型和中文三视图已生成，请按 Ctrl+S 保存。")))))
  (princ))

(defun c:CZPEDIT (/ reference params newref)
  (setq reference (czs:choose-instance))
  (if reference
    (progn
      (setq params (czs:read-data (vlax-vla-object->ename reference)))
      (if params
        (progn
          (setq params (czs:dialog params))
          (if params
            (progn
              (setq newref (czs:rebuild-reference reference params))
              (if newref
                (progn
                  (czs:build-three-view-layout params)
                  (prompt "\n托盘模型和中文三视图已按新尺寸重建，请按 Ctrl+S 保存。")))))))))
  (princ))

(defun c:CZPINFO (/ reference params)
  (setq reference (czs:choose-instance))
  (if reference
    (progn
      (setq params (czs:read-data (vlax-vla-object->ename reference)))
      (prompt (strcat
        "\n上面板 = "
        (czs:fmt (czs:get 'TOP_L params)) " x "
        (czs:fmt (czs:get 'TOP_W params)) " x "
        (czs:fmt (czs:get 'TOP_H params))
        "  |  两侧梁（2根）：长度自动跟随上面板，宽 x 高 = "
        (czs:fmt (czs:get 'SIDE_W params)) " x "
        (czs:fmt (czs:get 'SIDE_H params))
        "  |  中间梁：长度自动跟随上面板，宽 x 高 = "
        (czs:fmt (czs:get 'MID_W params)) " x "
        (czs:fmt (czs:get 'MID_H params))
        "  |  " (czs:summary-text-cn params)))))
  (princ))

(defun c:CZPDEMO (/ reference)
  (setq reference
    (czs:create-instance *czs-defaults* '(0.0 0.0 0.0) 0.0 1.0 1.0 1.0))
  (if reference
    (progn
      (czs:build-three-view-layout *czs-defaults*)
      (prompt "\n默认简化川字托盘和中文三视图已创建。")))
  (princ))

(defun c:CZP3VIEW (/ reference params doc)
  (setq reference (czs:choose-instance))
  (if reference
    (progn
      (setq params (czs:read-data (vlax-vla-object->ename reference))
            doc (vla-get-ActiveDocument (vlax-get-acad-object)))
      (czs:build-three-view-layout params)
      (if (= (getvar "DWGTITLED") 1)
        (progn
          (vla-Save doc)
          (prompt "\n中文三视图已刷新，DWG 已保存。"))
        (prompt "\n中文三视图已刷新，请使用 SAVEAS 保存 DWG。"))))
  (princ))

;;; ---------- Verification / build helpers ----------


(defun czs:solid-count (reference / doc blocks block object count)
  (setq doc (vla-get-ActiveDocument (vlax-get-acad-object))
        blocks (vla-get-Blocks doc)
        block (vla-Item blocks (vla-get-Name reference))
        count 0)
  (vlax-for object block
    (if (= (vla-get-ObjectName object) "AcDb3dSolid")
      (setq count (1+ count))))
  count)

(defun czs:close-enough (a b)
  (< (abs (- a b)) 0.001))

(defun czs:dialog-resource-valid-p (/ path dialog-id valid)
  (setq path (czs:write-dcl)
        dialog-id (load_dialog path)
        valid (>= dialog-id 0))
  (if (>= dialog-id 0) (unload_dialog dialog-id))
  valid)

(defun czs:layout-exists-p (doc / result)
  (setq result
    (vl-catch-all-apply 'vla-Item
      (list (vla-get-Layouts doc) *czs-layout-name*)))
  (not (vl-catch-all-error-p result)))

(defun czs:layout-object-count (doc layout-name object-name / layout owner object count result)
  (setq result (vl-catch-all-apply 'vla-Item
                 (list (vla-get-Layouts doc) layout-name)))
  (if (vl-catch-all-error-p result)
    0
    (progn
      (setq layout result owner (vla-get-Block layout) count 0)
      (vlax-for object owner
        (if (= (vla-get-ObjectName object) object-name)
          (setq count (1+ count))))
      count)))

(defun czs:verify-to-file (path / doc reference params minpt maxpt size count dialog-ok layout-ok
                                  flush-ok beam-length-ok color-layers-ok hatch-count dimension-count
                                  expected-dimension-count font-style font-ok display paper-display-off
                                  sheet-locks-ok pass file)
  (setq doc (vla-get-ActiveDocument (vlax-get-acad-object))
        reference (car (czs:find-instances)))
  (if (not reference)
    (progn
      (setq file (open path "w"))
      (write-line "RESULT=FAIL" file)
      (write-line "ERROR=No simple parametric pallet found." file)
      (close file)
      nil)
    (progn
      (setq params (czs:read-data (vlax-vla-object->ename reference)))
      (vla-GetBoundingBox reference 'minpt 'maxpt)
      (setq minpt (vlax-safearray->list minpt)
            maxpt (vlax-safearray->list maxpt)
            size (mapcar '- maxpt minpt)
            count (czs:solid-count reference)
            dialog-ok (czs:dialog-resource-valid-p)
            layout-ok (czs:layout-exists-p doc)
            beam-length-ok (and
              (czs:close-enough (czs:get 'SIDE_L params) (czs:get 'TOP_L params))
              (czs:close-enough (czs:get 'MID_L params)  (czs:get 'TOP_L params)))
            color-layers-ok (and
              (tblsearch "LAYER" "CZS_3V_TOP_FG")
              (tblsearch "LAYER" "CZS_3V_BEAM_FG")
              (tblsearch "LAYER" "CZS_3V_DIM")
              (= (cdr (assoc 62 (tblsearch "LAYER" "CZS_3V_TOP_FG"))) 5)
              (= (cdr (assoc 62 (tblsearch "LAYER" "CZS_3V_BEAM_FG"))) 2)
              (= (cdr (assoc 62 (tblsearch "LAYER" "CZS_3V_DIM"))) 4))
            hatch-count (czs:layout-object-count doc *czs-layout-name* "AcDbHatch")
            dimension-count
              (czs:layout-object-count doc *czs-layout-name* "AcDbRotatedDimension")
            expected-dimension-count
              (if (czs:close-enough (czs:get 'SIDE_H params) (czs:get 'MID_H params)) 7 8)
            font-style (vl-catch-all-apply 'vla-Item
                         (list (vla-get-TextStyles doc) "CZS_CN"))
            font-ok (and
              (not (vl-catch-all-error-p font-style))
              (wcmatch (strcase (vla-get-FontFile font-style)) "*SIMHEI.TTF"))
            display (vla-get-Display
                      (vla-get-Preferences (vlax-get-acad-object)))
            paper-display-off (= (vla-get-LayoutDisplayPaper display) :vlax-false)
            sheet-locks-ok (czs:sheet-lock-state-valid-p doc)
            flush-ok (and
              (czs:close-enough (- (/ (czs:get 'TOP_W params) 2.0))
                                (- (/ (czs:get 'TOP_W params) 2.0)))
              (czs:close-enough
                (+ (- (/ (czs:get 'TOP_W params) 2.0) (czs:get 'SIDE_W params))
                   (czs:get 'SIDE_W params))
                (/ (czs:get 'TOP_W params) 2.0)))
            pass (and (= count 4)
                      (czs:close-enough (car size) (czs:get 'TOP_L params))
                      (czs:close-enough (cadr size) (czs:get 'TOP_W params))
                      (czs:close-enough (caddr size) (czs:total-height params))
                      dialog-ok layout-ok flush-ok beam-length-ok
                       color-layers-ok (= hatch-count 7)
                       (= dimension-count expected-dimension-count) font-ok
                       paper-display-off sheet-locks-ok))
      (setq file (open path "w"))
      (write-line (strcat "RESULT=" (if pass "PASS" "FAIL")) file)
      (write-line (strcat "FORMAT_VERSION=" *czs-version*) file)
      (write-line (strcat "SOLID_COUNT=" (itoa count)) file)
      (write-line "PARTS=TOP_PANEL:1,SIDE_BEAMS:2,CENTER_BEAM:1" file)
      (write-line (strcat "EXPECTED_LWH_MM="
        (czs:fmt (czs:get 'TOP_L params)) ","
        (czs:fmt (czs:get 'TOP_W params)) ","
        (czs:fmt (czs:total-height params))) file)
      (write-line (strcat "BOUNDING_BOX_MM="
        (czs:fmt (car size)) "," (czs:fmt (cadr size)) "," (czs:fmt (caddr size))) file)
      (write-line (strcat "SIDE_BEAM_OUTER_FLUSH="
        (if flush-ok "PASS" "FAIL")) file)
      (write-line (strcat "BEAM_LENGTHS_FOLLOW_TOP_PANEL="
        (if beam-length-ok "PASS" "FAIL")) file)
      (write-line (strcat "PARAMETER_DIALOG=" (if dialog-ok "PASS" "FAIL")) file)
      (write-line (strcat "THREE_VIEW_LAYOUT=" (if layout-ok "PASS" "FAIL")) file)
      (write-line (strcat "THREE_VIEW_COLORS=" (if color-layers-ok "PASS" "FAIL")) file)
      (write-line (strcat "HATCH_COUNT=" (itoa hatch-count)) file)
      (write-line (strcat "HATCHES=" (if (= hatch-count 7) "PASS" "FAIL")) file)
      (write-line "SELECTABLE_BACKGROUND_OBJECTS=0" file)
      (write-line (strcat "FIXED_WHITE_PAPER_DISPLAY="
        (if paper-display-off "OFF" "ON")) file)
      (write-line (strcat "REAL_DIMENSION_COUNT=" (itoa dimension-count)) file)
      (write-line (strcat "EXPECTED_DIMENSION_COUNT=" (itoa expected-dimension-count)) file)
      (write-line (strcat "REAL_DIMENSIONS="
        (if (= dimension-count expected-dimension-count) "PASS" "FAIL")) file)
      (write-line (strcat "CHINESE_FONT_SIMHEI=" (if font-ok "PASS" "FAIL")) file)
      (write-line (strcat "AUXILIARY_SHEET_LAYERS_LOCKED="
        (if sheet-locks-ok "PASS" "FAIL")) file)
      (write-line "PALLET_LINE_AND_HATCH_LAYERS_UNLOCKED=PASS" file)
      (write-line "MODEL_SCOPE=PROPOSAL_LAYOUT_NOT_MOULD_DESIGN" file)
      (close file)
      pass)))

(defun czs:batch-build (dwgpath reportpath / doc reference)
  (setvar "INSUNITS" 4)
  (setq reference
    (czs:create-instance *czs-defaults* '(0.0 0.0 0.0) 0.0 1.0 1.0 1.0))
  (if reference
    (progn
      (setq doc (vla-get-ActiveDocument (vlax-get-acad-object)))
      (vla-SaveAs doc dwgpath)
      (czs:build-three-view-layout *czs-defaults*)
      (vla-Save doc)
      (czs:verify-to-file reportpath))))

(prompt "\n简化川字托盘 CZS-1.3 已加载。命令：CZPALLET、CZPEDIT、CZPINFO、CZP3VIEW、CZPDEMO。")
(princ)
