use rune::Icon;

pub struct Art {
    pub color: Icon,
    pub solid: Icon,
}

macro_rules! svg {
    ($form:literal, $file:literal) => {
        Icon::svg(concat!("shatter-", $form, "-", $file), include_str!(concat!("../icons/", $form, "/", $file, ".svg")))
    };
}

macro_rules! icons {
    ($form:literal: $($name:ident $file:literal,)*) => {
        $(pub static $name: Icon = svg!($form, $file);)*
    };
}

macro_rules! tools {
    ($($name:ident $file:literal,)*) => {
        $(pub static $name: Art = Art { color: svg!("color", $file), solid: svg!("solid", $file) };)*
    };
}

tools! {
    SELECT "select",
    HAND "hand",
    ARROW "arrow",
    LINE "line",
    RECT "rect",
    ELLIPSE "ellipse",
    TRIANGLE "triangle",
    POLYGON "polygon",
    STAR "star",
    FREEFORM "freeform",
    PEN "pen",
    MARKER "marker",
    TEXT "text",
    CALLOUT "callout",
    STEP "step",
    CURSOR "cursor",
    REDACT "redact",
    PIXELATE "pixelate",
    BLUR "blur",
    SPOTLIGHT "spotlight",
    MAGNIFY "magnify",
    ERASE "erase",
    IMAGE "image",
    CROP "crop",
    EMOJI "emoji",
    CUT "cut",
    WORDS "words",
    NETWORK "network",
    CLIPBOARD "clipboard",
    PATTERNS "patterns",
    REPORT "report",
    METADATA "metadata",
}

icons! {
    "color":
    CAPTURE "capture",
    AREA "area",
    WINDOW "window",
    SCREEN "screen",
    SCROLL "scroll",
    RECORD "record",
    DIRECTORY "folder",
    WARNING "warning",
}

icons! {
    "line":
    ALIGN_LEFT "align-left",
    ALIGN_CENTER_X "align-center-x",
    ALIGN_RIGHT "align-right",
    ALIGN_TOP "align-top",
    ALIGN_CENTER_Y "align-center-y",
    ALIGN_BOTTOM "align-bottom",
    SPACE_X "space-x",
    SPACE_Y "space-y",
    SEARCH "search",
    INFO "info",
    X "x",
    ARROWUPRIGHT "arrow-up-right",
    UNDO2 "undo",
    REDO2 "redo",
    MINUS "minus",
    PLUS "plus",
    CHECK "check",
    MORE "more",
    GRIP "grip",
    GROUP "group",
    SPLIT "split",
    PENLINE "pen-line",
    GRID2X2 "grid",
    LISTORDERED "list-ordered",
    COLUMNS "columns",
    FOLDER "folder",
    DOWNLOAD "download",
    CHEVRONLEFT "chevron-left",
    CHEVRONRIGHT "chevron-right",
    CHEVRONUP "chevron-up",
    CHEVRONDOWN "chevron-down",
    LOCK "lock",
    LOCKOPEN "lock-open",
    EYE "eye",
    EYEOFF "eye-off",
    TRASH2 "trash",
    COPY "copy",
    FOCUS "focus",
}
