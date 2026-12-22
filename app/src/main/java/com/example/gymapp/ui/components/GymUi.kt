package com.example.gymapp.ui.components

import androidx.compose.material3.TextButton
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.BasicAlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ProvideTextStyle
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.window.DialogProperties
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.style.LineBreak
import androidx.compose.ui.text.style.Hyphens
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.runtime.remember
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.getValue
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import com.example.gymapp.ui.theme.NightFill
import com.example.gymapp.ui.theme.NightSegmentPill
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import com.example.gymapp.ui.screens.MetricTilesLayout
import com.example.gymapp.ui.theme.Button
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.SwitchColors
import androidx.compose.material3.ButtonColors
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.IconButton
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.isSpecified
import androidx.compose.ui.unit.sp
import com.example.gymapp.R
import com.example.gymapp.ui.theme.BrandFill
import com.example.gymapp.ui.theme.BrandFillNight
import com.example.gymapp.ui.theme.accentMarkColor
import com.example.gymapp.ui.theme.HeroAccent
import com.example.gymapp.ui.theme.HeroAccentText
import com.example.gymapp.ui.theme.HeroActionLabel
import com.example.gymapp.ui.theme.HeroAccentNight
import com.example.gymapp.ui.theme.HeroAccentTextNight
import com.example.gymapp.ui.theme.HeroActionLabelNight
import com.example.gymapp.ui.theme.HeroOutline
import com.example.gymapp.ui.theme.HeroOutlineNight
import com.example.gymapp.ui.theme.HeroSupporting
import com.example.gymapp.ui.theme.HeroSupportingNight
import com.example.gymapp.ui.theme.HeroSurface
import com.example.gymapp.ui.theme.HeroSurfaceNight
import com.example.gymapp.ui.theme.HeroTile
import com.example.gymapp.ui.theme.HeroTileNight
import com.example.gymapp.ui.theme.HeroTitle
import com.example.gymapp.ui.theme.HeroTitleNight
import com.example.gymapp.ui.theme.GymCompactShape
import com.example.gymapp.ui.theme.GymControlShape
import com.example.gymapp.ui.theme.GymDataTypography
import com.example.gymapp.ui.theme.GymPanelShape
import com.example.gymapp.ui.theme.GymSpacing
import com.example.gymapp.util.formattedStringResource
import com.example.gymapp.ui.theme.TintedButton

private val DefaultAdaptiveContentWidth = 760.dp

internal fun adaptiveHorizontalPadding(
    windowWidth: Dp,
    minimumPadding: Dp = GymSpacing.ScreenHorizontal,
    maximumContentWidth: Dp = DefaultAdaptiveContentWidth
): Dp = if (windowWidth > maximumContentWidth + minimumPadding * 2) {
    (windowWidth - maximumContentWidth) / 2
} else {
    minimumPadding
}

@Composable
fun adaptiveScreenHorizontalPadding(
    maximumContentWidth: Dp = DefaultAdaptiveContentWidth
): Dp = adaptiveHorizontalPadding(
    windowWidth = LocalConfiguration.current.screenWidthDp.dp,
    maximumContentWidth = maximumContentWidth
)

/**
 * Filled tonal search field (iOS `gymTextFieldChrome` search row): surfaceVariant fill, control corner radius,
 * no outline or underline, leading search glyph and a trailing clear button while the query is not empty.
 */
@Composable
fun GymSearchField(
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    clearDescription: String,
    modifier: Modifier = Modifier,
    keyboardOptions: KeyboardOptions = KeyboardOptions.Default,
    keyboardActions: KeyboardActions = KeyboardActions.Default
) {
    TextField(
        value = value,
        onValueChange = onValueChange,
        modifier = modifier.semantics { contentDescription = placeholder },
        singleLine = true,
        keyboardOptions = keyboardOptions,
        keyboardActions = keyboardActions,
        shape = GymControlShape,
        leadingIcon = {
            Icon(Icons.Default.Search, contentDescription = null)
        },
        trailingIcon = if (value.isNotEmpty()) {
            {
                IconButton(onClick = { onValueChange("") }) {
                    Icon(Icons.Default.Close, contentDescription = clearDescription)
                }
            }
        } else {
            null
        },
        placeholder = { Text(placeholder) },
        colors = TextFieldDefaults.colors(
            focusedContainerColor = MaterialTheme.colorScheme.surfaceVariant,
            unfocusedContainerColor = MaterialTheme.colorScheme.surfaceVariant,
            disabledContainerColor = MaterialTheme.colorScheme.surfaceVariant,
            errorContainerColor = MaterialTheme.colorScheme.surfaceVariant,
            focusedIndicatorColor = Color.Transparent,
            unfocusedIndicatorColor = Color.Transparent,
            disabledIndicatorColor = Color.Transparent,
            errorIndicatorColor = Color.Transparent
        )
    )
}

@Composable
fun AppPanel(
    modifier: Modifier = Modifier,
    containerColor: Color = MaterialTheme.colorScheme.surface,
    contentColor: Color = MaterialTheme.colorScheme.onSurface,
    highlighted: Boolean = false,
    content: @Composable () -> Unit
) {
    val shape = GymPanelShape
    // A highlighted panel is the flat tonal hero surface with dark text, never a solid-blue fill.
    val panelColor = if (highlighted) HeroTone.surface else containerColor

    Surface(
        modifier = modifier,
        shape = shape,
        color = panelColor,
        contentColor = contentColor,
        tonalElevation = 0.dp,
        shadowElevation = 0.dp
    ) {
        CompositionLocalProvider(LocalContentColor provides contentColor) {
            content()
        }
    }
}

/**
 * Flat tonal hero palette (iOS `GymTheme.heroSurface`, PWA `--hero-surface`): one solid fill, a
 * hairline outline, dark text, light-grey / raised-grey inner tiles and a solid blue primary capsule.
 */
object HeroTone {
    val surface: Color @Composable get() = if (isSystemInDarkTheme()) HeroSurfaceNight else HeroSurface
    val outline: Color @Composable get() = if (isSystemInDarkTheme()) HeroOutlineNight else HeroOutline
    val title: Color @Composable get() = if (isSystemInDarkTheme()) HeroTitleNight else HeroTitle
    val supporting: Color @Composable get() = if (isSystemInDarkTheme()) HeroSupportingNight else HeroSupporting
    val tile: Color @Composable get() = if (isSystemInDarkTheme()) HeroTileNight else HeroTile
    /** Progress fill and the one emphasized value per card. */
    val accent: Color @Composable get() = if (isSystemInDarkTheme()) HeroAccentNight else HeroAccent
    /** Text and glyph colour for the emphasized value; [accent] stays the fill colour. */
    val accentText: Color @Composable get() = if (isSystemInDarkTheme()) HeroAccentTextNight else HeroAccentText
    /** Progress track (same as the outline). */
    val track: Color @Composable get() = outline
    /** Label colour of secondary (tonal or text) actions. */
    val actionLabel: Color @Composable get() = if (isSystemInDarkTheme()) HeroActionLabelNight else HeroActionLabel
}

/** Solid primary capsule inside a hero card: brand fill with a white label. */
@Composable
fun heroPrimaryButtonColors(): ButtonColors = brandButtonColors()

/** Tinted secondary action inside a hero card: accent 15% capsule, accent label, no border. */
@Composable
fun heroSecondaryButtonColors(): ButtonColors {
    val primary = MaterialTheme.colorScheme.primary
    return ButtonDefaults.buttonColors(
        containerColor = primary.copy(alpha = 0.15f),
        contentColor = HeroTone.actionLabel,
        disabledContainerColor = primary.copy(alpha = 0.07f),
        disabledContentColor = HeroTone.actionLabel.copy(alpha = 0.38f)
    )
}

/** Secondary action inside a hero card used with an outlined button: same borderless tinted capsule. */
@Composable
fun heroSecondaryOutlinedColors(): ButtonColors = heroSecondaryButtonColors()

/** Secondary hero actions carry no outline; the tint is the affordance. */
@Composable
fun heroSecondaryBorder(): BorderStroke? = null

/** Text-style secondary action inside a hero card (no fill). */
@Composable
fun heroTextButtonColors(): ButtonColors = ButtonDefaults.buttonColors(
    containerColor = Color.Transparent,
    contentColor = HeroTone.actionLabel
)

@Composable
fun HeroPanel(
    modifier: Modifier = Modifier,
    contentPadding: Dp = 20.dp,
    content: @Composable () -> Unit
) {
    val shape = GymPanelShape
    // Hero panels represent the current focus: a flat tonal surface with dark text.
    val title = HeroTone.title
    Surface(
        modifier = modifier,
        shape = shape,
        color = HeroTone.surface,
        contentColor = title,
        tonalElevation = 0.dp,
        shadowElevation = 0.dp
    ) {
        CompositionLocalProvider(LocalContentColor provides title) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(contentPadding)
            ) {
                content()
            }
        }
    }
}

/**
 * Compact tonal hero container (iOS `GymHeroPanel`) used where a full [HeroPanel] would dominate
 * the screen.
 */
@Composable
fun BrandHeroPanel(
    modifier: Modifier = Modifier,
    contentPadding: Dp = 16.dp,
    content: @Composable () -> Unit
) {
    BrandHeroPanel(
        modifier = modifier,
        contentPadding = PaddingValues(contentPadding),
        content = content
    )
}

/** [BrandHeroPanel] with per-edge content padding (e.g. the compact identity strip on Auth). */
@Composable
fun BrandHeroPanel(
    modifier: Modifier = Modifier,
    contentPadding: PaddingValues,
    content: @Composable () -> Unit
) {
    val title = HeroTone.title
    CompositionLocalProvider(LocalContentColor provides title) {
        Box(
            modifier = modifier
                .clip(GymPanelShape)
                .background(HeroTone.surface)
                .padding(contentPadding)
        ) {
            content()
        }
    }
}

@Composable
fun SectionTitle(
    eyebrow: String,
    title: String,
    supporting: String? = null,
    modifier: Modifier = Modifier
) {
    Column(
        modifier = modifier,
        verticalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        if (sectionTitleShowsEyebrow(eyebrow)) {
            Text(
                text = eyebrow,
                style = MaterialTheme.typography.labelMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
        }
        Text(
            text = title,
            modifier = Modifier.semantics { heading() },
            style = MaterialTheme.typography.titleLarge,
            color = MaterialTheme.colorScheme.onSurface
        )
        if (!supporting.isNullOrBlank()) {
            Text(
                text = supporting,
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
        }
    }
}

internal fun sectionTitleShowsEyebrow(eyebrow: String): Boolean = eyebrow.isNotBlank()

/**
 * Linear progress bar shared by the Progress screens. Matches iOS: a plain filled track with no
 * Material3 stop-indicator dot and no gap between the indicator and the track.
 */
@Composable
fun GymProgressBar(
    progress: () -> Float,
    modifier: Modifier = Modifier,
    color: Color = accentMarkColor(),
    trackColor: Color = MaterialTheme.colorScheme.surfaceVariant
) {
    LinearProgressIndicator(
        progress = { progress().coerceIn(0f, 1f) },
        modifier = modifier,
        color = color,
        trackColor = trackColor,
        gapSize = 0.dp,
        drawStopIndicator = {}
    )
}

/** Smallest fraction of the style size a single-word label may shrink to. */
internal const val WORD_SHRINK_MIN_SCALE = 0.75f
private const val WORD_SHRINK_STEP = 0.05f

/** True when [text] is a single word that must never be broken across lines. */
internal fun isSingleWordLabel(text: String): Boolean {
    val trimmed = text.trim()
    return trimmed.isNotEmpty() && trimmed.none { it.isWhitespace() }
}

/**
 * Next shrink factor for a single-word label that still overflows, or the same factor once the
 * [WORD_SHRINK_MIN_SCALE] floor is reached.
 */
internal fun nextWordShrinkScale(current: Float): Float =
    (current - WORD_SHRINK_STEP).coerceAtLeast(WORD_SHRINK_MIN_SCALE)

private fun TextUnit.scaledBy(scale: Float): TextUnit =
    if (isSpecified) this * scale else this

/**
 * Label text that never breaks inside a word (like iOS `minimumScaleFactor`): a single word stays
 * on one line and shrinks down to [WORD_SHRINK_MIN_SCALE] of the style size until it fits, while
 * multi-word labels wrap at word boundaries up to [maxLines].
 */
@Composable
fun WordShrinkText(
    text: String,
    style: TextStyle,
    modifier: Modifier = Modifier,
    fontWeight: FontWeight? = null,
    color: Color = Color.Unspecified,
    textAlign: TextAlign? = null,
    maxLines: Int = 2
) {
    val baseStyle = style.copy(hyphens = Hyphens.None, lineBreak = LineBreak.Heading)
    if (!isSingleWordLabel(text)) {
        Text(
            text = text,
            modifier = modifier,
            style = baseStyle,
            fontWeight = fontWeight,
            color = color,
            textAlign = textAlign,
            maxLines = maxLines,
            overflow = TextOverflow.Ellipsis
        )
        return
    }
    var scale by remember(text, style) { mutableFloatStateOf(1f) }
    var fits by remember(text, style) { mutableStateOf(false) }
    Text(
        text = text,
        modifier = modifier.drawWithContent { if (fits) drawContent() },
        style = baseStyle.copy(
            fontSize = baseStyle.fontSize.scaledBy(scale),
            lineHeight = baseStyle.lineHeight.scaledBy(scale)
        ),
        fontWeight = fontWeight,
        color = color,
        textAlign = textAlign,
        maxLines = 1,
        softWrap = false,
        overflow = TextOverflow.Ellipsis,
        onTextLayout = { layout ->
            if (layout.hasVisualOverflow && scale > WORD_SHRINK_MIN_SCALE) {
                scale = nextWordShrinkScale(scale)
            } else {
                fits = true
            }
        }
    )
}

@Composable
fun MetricTile(
    label: String,
    value: String,
    modifier: Modifier = Modifier,
    emphasized: Boolean = false,
    onHero: Boolean = false,
    utilityValue: Boolean = false,
    compactValue: Boolean = false,
    // Spoken form of [value] for TalkBack ("1 hour 5 minutes" for "1 h 5 min"); null reads [value].
    valueDescription: String? = null
) {
    val shape = GymCompactShape
    val tileContainerColor = if (onHero) {
        HeroTone.tile
    } else {
        MaterialTheme.colorScheme.surfaceVariant
    }
    val tileContentColor = if (onHero) {
        HeroTone.title
    } else {
        MaterialTheme.colorScheme.onSurface
    }
    val labelColor = if (onHero) {
        HeroTone.supporting
    } else {
        MaterialTheme.colorScheme.onSurfaceVariant
    }

    val valueStyle = metricTileValueStyle(
        emphasized = emphasized,
        utilityValue = utilityValue,
        compactValue = compactValue
    )
    // Values stay on one line and shrink to fit instead of wrapping or hyphenating.
    var valueScale by remember(value, valueStyle) { mutableFloatStateOf(1f) }
    var valueFits by remember(value, valueStyle) { mutableStateOf(false) }

    Column(
        modifier = modifier
            .fillMaxHeight()
            .heightIn(min = 78.dp)
            .clip(shape)
            .background(tileContainerColor, shape)
            // One TalkBack stop per tile (label, then value), like iOS GymMetricTile.
            .then(
                if (valueDescription != null) {
                    Modifier.clearAndSetSemantics { contentDescription = "$label, $valueDescription" }
                } else {
                    Modifier.semantics(mergeDescendants = true) {}
                }
            )
            .padding(MetricTilesLayout.TilePaddingDp.dp),
        verticalArrangement = Arrangement.spacedBy(5.dp)
    ) {
        // One label style for every tile of a row (like iOS): multi-word labels wrap at word
        // boundaries up to two lines, a single word stays whole on one line; nothing shrinks per tile.
        Text(
            text = label,
            style = MaterialTheme.typography.bodySmall.copy(
                hyphens = Hyphens.None,
                lineBreak = LineBreak.Heading
            ),
            fontWeight = FontWeight.SemiBold,
            color = labelColor,
            maxLines = if (isSingleWordLabel(label)) 1 else 2,
            softWrap = !isSingleWordLabel(label),
            overflow = TextOverflow.Ellipsis
        )
        Text(
            text = value,
            style = valueStyle.copy(
                fontSize = valueStyle.fontSize * valueScale,
                lineHeight = valueStyle.lineHeight * valueScale,
                hyphens = Hyphens.None
            ),
            fontWeight = FontWeight.Bold,
            color = tileContentColor,
            maxLines = 1,
            softWrap = false,
            overflow = TextOverflow.Clip,
            onTextLayout = { layout ->
                if (layout.hasVisualOverflow && valueScale > METRIC_TILE_MIN_VALUE_SCALE) {
                    valueScale = (valueScale - METRIC_TILE_VALUE_SCALE_STEP)
                        .coerceAtLeast(METRIC_TILE_MIN_VALUE_SCALE)
                } else {
                    valueFits = true
                }
            },
            modifier = Modifier.drawWithContent { if (valueFits) drawContent() }
        )
    }
}

private const val METRIC_TILE_MIN_VALUE_SCALE = 0.6f
private const val METRIC_TILE_VALUE_SCALE_STEP = 0.08f

@Composable
private fun metricTileValueStyle(
    emphasized: Boolean,
    utilityValue: Boolean,
    compactValue: Boolean
): TextStyle = when {
    compactValue -> MaterialTheme.typography.titleMedium
    utilityValue && emphasized -> GymDataTypography.copy(fontSize = 20.sp, lineHeight = 26.sp)
    utilityValue -> GymDataTypography.copy(fontSize = 16.sp, lineHeight = 22.sp)
    emphasized -> MaterialTheme.typography.titleLarge
    else -> MaterialTheme.typography.titleMedium
}

@Composable
fun InfoPill(
    text: String,
    modifier: Modifier = Modifier,
    accent: Color = MaterialTheme.colorScheme.primary,
    leadingIcon: ImageVector? = null,
    onHero: Boolean = false,
    maxLines: Int = 2
) {
    // On a hero card the pill is a solid tile-coloured chip with the title colour; otherwise it is a
    // borderless tint of the accent, 10% on light and 15% on dark (same as iOS `GymInfoPill`): accent
    // text stays >= 4.5:1 on the card and on the light screen ground.
    Surface(
        modifier = modifier,
        color = if (onHero) HeroTone.tile else accent.copy(alpha = if (isSystemInDarkTheme()) 0.15f else 0.10f),
        contentColor = if (onHero) HeroTone.title else accent,
        shape = RoundedCornerShape(999.dp)
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 11.dp, vertical = 7.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            if (leadingIcon != null) {
                Icon(
                    imageVector = leadingIcon,
                    contentDescription = null,
                    modifier = Modifier.size(16.dp)
                )
            }
            Text(
                text = text,
                style = MaterialTheme.typography.bodySmall,
                fontWeight = FontWeight.SemiBold,
                maxLines = maxLines,
                overflow = TextOverflow.Ellipsis
            )
        }
    }
}

@Composable
fun EmptyStatePanel(
    title: String,
    supporting: String? = null,
    modifier: Modifier = Modifier,
    actionLabel: String? = null,
    onAction: (() -> Unit)? = null,
    icon: ImageVector? = null,
    actionMaxLines: Int = Int.MAX_VALUE,
    secondaryActionLabel: String? = null,
    onSecondaryAction: (() -> Unit)? = null
) {
    val centered = icon != null
    AppPanel(
        modifier = modifier
    ) {
        Column(
            modifier = (if (centered) Modifier.fillMaxWidth() else Modifier)
                .padding(GymSpacing.XLarge),
            horizontalAlignment = if (centered) Alignment.CenterHorizontally else Alignment.Start,
            verticalArrangement = Arrangement.spacedBy(GymSpacing.Small)
        ) {
            if (icon != null) {
                Icon(
                    imageVector = icon,
                    contentDescription = null,
                    modifier = Modifier.size(32.dp),
                    tint = MaterialTheme.colorScheme.primary
                )
            }
            Text(
                text = title,
                modifier = Modifier.semantics { heading() },
                style = MaterialTheme.typography.titleMedium,
                textAlign = if (centered) TextAlign.Center else TextAlign.Unspecified
            )
            if (!supporting.isNullOrBlank()) {
                Text(
                    text = supporting,
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    textAlign = if (centered) TextAlign.Center else TextAlign.Unspecified
                )
            }
            if (!actionLabel.isNullOrBlank() && onAction != null) {
                Button(
                    onClick = onAction,
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = GymSpacing.MinimumTouch)
                ) {
                    Text(actionLabel, maxLines = actionMaxLines, overflow = TextOverflow.Ellipsis)
                }
            }
            if (!secondaryActionLabel.isNullOrBlank() && onSecondaryAction != null) {
                TextButton(
                    onClick = onSecondaryAction,
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = GymSpacing.MinimumTouch)
                ) {
                    Text(secondaryActionLabel)
                }
            }
        }
    }
}

@Composable
fun ScreenHeader(
    title: String,
    supporting: String? = null,
    modifier: Modifier = Modifier,
    trailing: (@Composable () -> Unit)? = null
) {
    val titleColumn: @Composable (Modifier) -> Unit = { columnModifier ->
        Column(
            modifier = columnModifier,
            verticalArrangement = Arrangement.spacedBy(GymSpacing.XSmall)
        ) {
            Text(
                text = title,
                modifier = Modifier.semantics { heading() },
                style = MaterialTheme.typography.headlineLarge,
                color = MaterialTheme.colorScheme.onSurface
            )
            if (!supporting.isNullOrBlank()) {
                Text(
                    text = supporting,
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        }
    }
    if (trailing == null) {
        titleColumn(modifier.fillMaxWidth())
    } else {
        Row(
            modifier = modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(GymSpacing.Medium)
        ) {
            titleColumn(Modifier.weight(1f))
            trailing()
        }
    }
}

/** Brand fill shared with iOS (`GymTheme.brandFill`): solid base color per appearance. */
@Composable
fun brandFillColor(): Color =
    if (isSystemInDarkTheme()) BrandFillNight else BrandFill

/**
 * Primary-action colors shared with iOS (`GymPrimaryButtonStyle(fillColor: brandFill)`): the brand
 * fill with white content, so the button sits in the same blue family as the brand hero.
 */
@Composable
fun brandButtonColors(): ButtonColors {
    val fill = brandFillColor()
    return ButtonDefaults.buttonColors(
        containerColor = fill,
        contentColor = Color.White,
        disabledContainerColor = fill.copy(alpha = 0.6f),
        disabledContentColor = Color.White.copy(alpha = 0.85f)
    )
}

data class GymSegmentItem<T>(
    val value: T,
    val label: String
)

@Composable
fun <T> GymSegmentedControl(
    items: List<GymSegmentItem<T>>,
    selected: T,
    onSelected: (T) -> Unit,
    modifier: Modifier = Modifier
) {
    if (items.isEmpty()) return
    BoxWithConstraints(modifier = modifier.fillMaxWidth()) {
        val fontScale = androidx.compose.ui.platform.LocalDensity.current.fontScale
        val stackVertically = maxWidth < 280.dp || fontScale >= 1.8f
        val useTwoColumns = items.size >= 4 && (maxWidth < 480.dp || fontScale > 1.15f)
        // One font scale for every segment label: whichever label overflows lowers it for all of them.
        var labelScale by remember(items.map { it.label }, stackVertically, useTwoColumns, fontScale) {
            mutableFloatStateOf(1f)
        }
        // Same pill as iOS `GymTheme.segmentPill`: white on light, system gray on dark (NightFill was
        // only 1.2:1 against the track, so the selected segment barely read).
        val segmentPillColor = if (isSystemInDarkTheme()) NightSegmentPill else Color.White
        val content: @Composable (GymSegmentItem<T>, Modifier) -> Unit = { item, itemModifier ->
            val isSelected = item.value == selected
            Surface(
                modifier = itemModifier
                    .heightIn(min = SEGMENT_MIN_HEIGHT)
                    .selectable(
                        selected = isSelected,
                        role = Role.Tab,
                        onClick = { onSelected(item.value) }
                    ),
                shape = RoundedCornerShape(8.dp),
                color = if (isSelected) segmentPillColor else Color.Transparent,
                contentColor = if (isSelected) {
                    MaterialTheme.colorScheme.onSurface
                } else {
                    MaterialTheme.colorScheme.onSurfaceVariant
                }
            ) {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = GymSpacing.Medium, vertical = GymSpacing.Small),
                    contentAlignment = Alignment.Center
                ) {
                    val singleWord = isSingleWordLabel(item.label)
                    val labelStyle = MaterialTheme.typography.labelLarge.copy(
                        hyphens = Hyphens.None,
                        lineBreak = LineBreak.Heading
                    )
                    Text(
                        text = item.label,
                        style = labelStyle.copy(
                            fontSize = labelStyle.fontSize.scaledBy(labelScale),
                            lineHeight = labelStyle.lineHeight.scaledBy(labelScale)
                        ),
                        fontWeight = FontWeight.SemiBold,
                        textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                        maxLines = if (singleWord) 1 else 2,
                        softWrap = !singleWord,
                        overflow = TextOverflow.Ellipsis,
                        onTextLayout = { layout ->
                            if (layout.hasVisualOverflow && labelScale > WORD_SHRINK_MIN_SCALE) {
                                labelScale = nextWordShrinkScale(labelScale)
                            }
                        }
                    )
                }
            }
        }

        // Native segmented control: one rounded track with a raised pill under the selected segment.
        Box(
            Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(10.dp))
                .background(MaterialTheme.colorScheme.surfaceVariant)
                .padding(2.dp)
        ) {
        if (stackVertically) {
            Column(
                modifier = Modifier.selectableGroup(),
                verticalArrangement = Arrangement.spacedBy(2.dp)
            ) {
                items.forEach { item -> content(item, Modifier.fillMaxWidth()) }
            }
        } else if (useTwoColumns) {
            Column(Modifier.selectableGroup(), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                items.chunked(2).forEach { group ->
                    Row(horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                        group.forEach { item -> content(item, Modifier.weight(1f)) }
                        if (group.size == 1) androidx.compose.foundation.layout.Spacer(Modifier.weight(1f))
                    }
                }
            }
        } else {
            Row(
                modifier = Modifier.selectableGroup(),
                horizontalArrangement = Arrangement.spacedBy(2.dp)
            ) {
                items.forEach { item -> content(item, Modifier.weight(1f)) }
            }
        }
        }
    }
}

private val SEGMENT_MIN_HEIGHT = 40.dp

data class GymMetric(
    val label: String,
    val value: String,
    val emphasized: Boolean = false
)

internal data class SpotterSetSemanticState(
    val ordinal: Int,
    val isCompleted: Boolean
)

internal fun spotterSetSemanticStates(
    completed: List<Boolean>
): List<SpotterSetSemanticState> = completed.mapIndexed { index, isCompleted ->
    SpotterSetSemanticState(ordinal = index + 1, isCompleted = isCompleted)
}

@Composable
fun MetricStrip(
    metrics: List<GymMetric>,
    modifier: Modifier = Modifier,
    onHero: Boolean = false
) {
    if (metrics.isEmpty()) return
    BoxWithConstraints(modifier = modifier.fillMaxWidth()) {
        val columnCount = when {
            metrics.size == 1 -> 1
            // Four metrics as 3 + 1 would stretch the last tile across the row; keep a 2 x 2 grid.
            maxWidth < 330.dp || metrics.size == 4 -> 2
            else -> minOf(3, metrics.size)
        }
        Column(verticalArrangement = Arrangement.spacedBy(GymSpacing.Small)) {
            metrics.chunked(columnCount).forEach { rowMetrics ->
                if (rowMetrics.size == 1) {
                    val metric = rowMetrics.single()
                    MetricTile(
                        label = metric.label,
                        value = metric.value,
                        modifier = Modifier.fillMaxWidth(),
                        emphasized = metric.emphasized,
                        onHero = onHero,
                        utilityValue = true
                    )
                } else {
                    Row(
                        modifier = Modifier.fillMaxWidth().height(IntrinsicSize.Min),
                        horizontalArrangement = Arrangement.spacedBy(GymSpacing.Small)
                    ) {
                        rowMetrics.forEach { metric ->
                            MetricTile(
                                label = metric.label,
                                value = metric.value,
                                modifier = Modifier.weight(1f),
                                emphasized = metric.emphasized,
                                onHero = onHero,
                                utilityValue = true
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun SpotterLaneCard(
    exerciseName: String,
    selfLabel: String,
    selfCompleted: List<Boolean>,
    peerLabel: String,
    peerCompleted: List<Boolean>,
    modifier: Modifier = Modifier
) {
    AppPanel(
        modifier = modifier.fillMaxWidth(),
        containerColor = MaterialTheme.colorScheme.surfaceVariant
    ) {
        Column(
            modifier = Modifier.padding(GymSpacing.Medium),
            verticalArrangement = Arrangement.spacedBy(GymSpacing.Medium)
        ) {
            Text(
                text = exerciseName,
                style = MaterialTheme.typography.titleSmall,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis
            )
            SpotterSetRail(
                label = selfLabel,
                completed = selfCompleted,
                accent = MaterialTheme.colorScheme.primary
            )
            SpotterSetRail(
                label = peerLabel,
                completed = peerCompleted,
                accent = MaterialTheme.colorScheme.tertiary
            )
        }
    }
}

@Composable
private fun SpotterSetRail(
    label: String,
    completed: List<Boolean>,
    accent: Color
) {
    val completedCount = completed.count { it }
    val semanticStates = spotterSetSemanticStates(completed)
    val exactStateDescriptions = semanticStates.map { state ->
        formattedStringResource(
            if (state.isCompleted) {
                com.example.gymapp.R.string.live_workout_set_completed_accessibility
            } else {
                com.example.gymapp.R.string.live_workout_set_pending_accessibility
            },
            state.ordinal
        )
    }
    val progressDescription = formattedStringResource(
        com.example.gymapp.R.string.live_workout_set_progress_accessibility,
        completedCount,
        completed.size
    )
    Column(
        modifier = Modifier.clearAndSetSemantics {
            contentDescription = buildString {
                append(label)
                if (exactStateDescriptions.isNotEmpty()) {
                    append(". ")
                    append(exactStateDescriptions.joinToString(separator = ". "))
                }
            }
            stateDescription = progressDescription
        },
        verticalArrangement = Arrangement.spacedBy(GymSpacing.XSmall)
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(GymSpacing.Small),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = label,
                style = MaterialTheme.typography.labelLarge,
                modifier = Modifier.weight(1f),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            Text(
                text = "$completedCount/${completed.size}",
                style = GymDataTypography,
                color = accent
            )
        }
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(GymSpacing.XSmall)
        ) {
            semanticStates.forEach { state ->
                Surface(
                    modifier = Modifier.size(12.dp),
                    shape = RoundedCornerShape(4.dp),
                    color = if (state.isCompleted) accent else accent.copy(alpha = 0.14f),
                    border = BorderStroke(
                        1.dp,
                        accent.copy(alpha = if (state.isCompleted) 0.8f else 0.24f)
                    ),
                    content = {}
                )
            }
        }
    }
}

@Composable
fun SocialActionCard(
    eyebrow: String,
    title: String,
    supporting: String,
    primaryLabel: String,
    onPrimary: () -> Unit,
    secondaryLabel: String? = null,
    onSecondary: (() -> Unit)? = null,
    modifier: Modifier = Modifier,
    enabled: Boolean = true
) {
    AppPanel(modifier = modifier.fillMaxWidth(), highlighted = true) {
        Column(
            modifier = Modifier.padding(GymSpacing.Large),
            verticalArrangement = Arrangement.spacedBy(GymSpacing.Medium)
        ) {
            SectionTitle(eyebrow = eyebrow, title = title, supporting = supporting)
            Button(
                onClick = onPrimary,
                enabled = enabled,
                modifier = Modifier.fillMaxWidth().heightIn(min = GymSpacing.MinimumTouch)
            ) {
                Text(primaryLabel, maxLines = 2, overflow = TextOverflow.Ellipsis)
            }
            if (!secondaryLabel.isNullOrBlank() && onSecondary != null) {
                TintedButton(
                    onClick = onSecondary,
                    enabled = enabled,
                    modifier = Modifier.fillMaxWidth().heightIn(min = GymSpacing.MinimumTouch)
                ) {
                    Text(secondaryLabel, maxLines = 2, overflow = TextOverflow.Ellipsis)
                }
            }
        }
    }
}

@Composable
fun LoadingStatePanel(
    modifier: Modifier = Modifier,
    label: String? = null
) {
    val accessibilityLabel = label ?: stringResource(R.string.state_loading)
    AppPanel(modifier = modifier.fillMaxWidth()) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .semantics(mergeDescendants = true) {
                    contentDescription = accessibilityLabel
                    liveRegion = LiveRegionMode.Polite
                }
                .padding(GymSpacing.XLarge),
            horizontalArrangement = Arrangement.Center,
            verticalAlignment = Alignment.CenterVertically
        ) {
            CircularProgressIndicator(modifier = Modifier.size(24.dp), strokeWidth = 2.dp)
            if (!label.isNullOrBlank()) {
                Text(
                    text = label,
                    style = MaterialTheme.typography.bodyMedium,
                    modifier = Modifier.padding(start = GymSpacing.Medium)
                )
            }
        }
    }
}

/** Tabular figures on the default font, matching iOS `.monospacedDigit()` for numeric readouts. */
fun TextStyle.tabularDigits(): TextStyle = copy(fontFeatureSettings = "tnum")

/** Switch colors with the accent fill as the "on" track and a white thumb (the pale dark primary would weaken the thumb). */
@Composable
fun gymSwitchColors(): SwitchColors = SwitchDefaults.colors(
    checkedTrackColor = brandFillColor(),
    checkedThumbColor = Color.White,
    checkedBorderColor = brandFillColor(),
    // The "off" track keeps the system fill grey on dark (#3A3A3C); the Material default role is the
    // inner tile colour, which is too close to a grouped card.
    uncheckedTrackColor = if (isSystemInDarkTheme()) NightFill else MaterialTheme.colorScheme.surfaceContainerHighest
)

/** What a [GymAlertDialogButton] does, which picks its label colour. */
enum class GymAlertDialogButtonRole {
    /** Backs out without changes: neutral label. */
    Cancel,
    /** Confirms a safe action: accent label. */
    Default,
    /** Confirms a deletion or another action that cannot be undone: red label. */
    Destructive
}

/**
 * Confirmation dialog in the iPhone alert layout: a 17sp semibold title and secondary body text, both
 * start-aligned, over two equal-width neutral capsules (dismiss at the start, confirm at the end). When
 * the two labels do not fit side by side (long translations, large fonts) the capsules stack full
 * width, confirm on top. The text scrolls when it is taller than the window, so the buttons stay on screen.
 *
 * Three or more actions: pass the middle ones as [extraButtons]. Every action is then a full-width
 * capsule in one column, [confirmButton] first, [extraButtons] in the order they are emitted and
 * [dismissButton] (Cancel) last. [stackButtons] forces that column for two actions too, so a dialog
 * whose middle action is conditional keeps one layout; an action that emits nothing takes no space.
 *
 * The container is `surface` and the capsules are the inner-tile tone (white + light grey, or
 * `#1C1C1E` + `#2C2C2E`), so every label keeps >= 4.5:1. Enter and exit are the platform dialog window
 * transition, which follows the system animation scale. Buttons are [GymAlertDialogButton]s.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun GymAlertDialog(
    onDismissRequest: () -> Unit,
    title: String,
    confirmButton: @Composable () -> Unit,
    modifier: Modifier = Modifier,
    dismissButton: (@Composable () -> Unit)? = null,
    extraButtons: (@Composable () -> Unit)? = null,
    stackButtons: Boolean = extraButtons != null,
    properties: DialogProperties = DialogProperties(),
    text: (@Composable () -> Unit)? = null
) {
    BasicAlertDialog(
        onDismissRequest = onDismissRequest,
        modifier = modifier,
        properties = properties
    ) {
        Surface(
            shape = GymPanelShape,
            color = MaterialTheme.colorScheme.surface,
            contentColor = MaterialTheme.colorScheme.onSurface,
            tonalElevation = 0.dp,
            shadowElevation = 0.dp
        ) {
            Column(modifier = Modifier.padding(GymSpacing.Large)) {
                Column(
                    modifier = Modifier
                        .weight(1f, fill = false)
                        .verticalScroll(rememberScrollState())
                        .padding(start = GymSpacing.Small, top = GymSpacing.Small, end = GymSpacing.Small),
                    verticalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    Text(
                        text = title,
                        style = MaterialTheme.typography.titleMedium,
                        modifier = Modifier.semantics { heading() }
                    )
                    if (text != null) {
                        CompositionLocalProvider(
                            LocalContentColor provides MaterialTheme.colorScheme.onSurfaceVariant
                        ) {
                            ProvideTextStyle(MaterialTheme.typography.bodyMedium, text)
                        }
                    }
                }
                Spacer(Modifier.height(GymSpacing.XLarge))
                if (stackButtons) {
                    GymAlertDialogStackedButtons(
                        confirmButton = confirmButton,
                        extraButtons = extraButtons,
                        dismissButton = dismissButton
                    )
                } else {
                    GymAlertDialogButtons(confirmButton = confirmButton, dismissButton = dismissButton)
                }
            }
        }
    }
}

/** Equal halves when both labels fit on one line each, otherwise stacked full width (confirm first). */
@Composable
private fun GymAlertDialogButtons(
    confirmButton: @Composable () -> Unit,
    dismissButton: (@Composable () -> Unit)?
) {
    Layout(
        modifier = Modifier.fillMaxWidth(),
        content = {
            Box(propagateMinConstraints = true) { confirmButton() }
            if (dismissButton != null) Box(propagateMinConstraints = true) { dismissButton() }
        }
    ) { measurables, constraints ->
        val gap = GymSpacing.Small.roundToPx()
        val confirm = measurables[0]
        val dismiss = measurables.getOrNull(1)
        val confirmWidth = confirm.maxIntrinsicWidth(Constraints.Infinity)
        val dismissWidth = dismiss?.maxIntrinsicWidth(Constraints.Infinity) ?: 0
        val width = if (constraints.hasBoundedWidth) {
            constraints.maxWidth
        } else {
            maxOf(confirmWidth, dismissWidth) * 2 + gap
        }
        val half = (width - gap) / 2
        when {
            dismiss == null -> {
                val placeable = confirm.measure(Constraints.fixedWidth(width))
                layout(width, placeable.height) { placeable.placeRelative(0, 0) }
            }
            confirmWidth <= half && dismissWidth <= half -> {
                val height = maxOf(confirm.minIntrinsicHeight(half), dismiss.minIntrinsicHeight(half))
                val slot = Constraints.fixed(half, height)
                val dismissPlaceable = dismiss.measure(slot)
                val confirmPlaceable = confirm.measure(slot)
                layout(width, height) {
                    dismissPlaceable.placeRelative(0, 0)
                    confirmPlaceable.placeRelative(width - half, 0)
                }
            }
            else -> {
                val slot = Constraints.fixedWidth(width)
                val confirmPlaceable = confirm.measure(slot)
                val dismissPlaceable = dismiss.measure(slot)
                layout(width, confirmPlaceable.height + gap + dismissPlaceable.height) {
                    confirmPlaceable.placeRelative(0, 0)
                    dismissPlaceable.placeRelative(0, confirmPlaceable.height + gap)
                }
            }
        }
    }
}

/**
 * Every action full width in one column: confirm, then the extra actions, dismiss last. A slot that
 * emits nothing (a conditional action that is hidden) has no height and takes no gap.
 */
@Composable
private fun GymAlertDialogStackedButtons(
    confirmButton: @Composable () -> Unit,
    extraButtons: (@Composable () -> Unit)?,
    dismissButton: (@Composable () -> Unit)?
) {
    Layout(
        modifier = Modifier.fillMaxWidth(),
        content = {
            Box(propagateMinConstraints = true) { confirmButton() }
            extraButtons?.invoke()
            if (dismissButton != null) Box(propagateMinConstraints = true) { dismissButton() }
        }
    ) { measurables, constraints ->
        val gap = GymSpacing.Small.roundToPx()
        val width = if (constraints.hasBoundedWidth) {
            constraints.maxWidth
        } else {
            measurables.maxOfOrNull { it.maxIntrinsicWidth(Constraints.Infinity) } ?: 0
        }
        val slot = Constraints.fixedWidth(width)
        val placeables = measurables.map { it.measure(slot) }.filter { it.height > 0 }
        val height = placeables.sumOf { it.height } + gap * (placeables.size - 1).coerceAtLeast(0)
        layout(width, height) {
            var y = 0
            placeables.forEach { placeable ->
                placeable.placeRelative(0, y)
                y += placeable.height + gap
            }
        }
    }
}

/**
 * A [GymAlertDialog] action: neutral tonal capsule at least 48dp tall with a 16sp semibold label
 * coloured by [role]. Pressing scales it to 0.97 (skipped when animations are off) on top of the
 * app-wide press tint.
 */
@Composable
fun GymAlertDialogButton(
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    role: GymAlertDialogButtonRole = GymAlertDialogButtonRole.Default,
    content: @Composable RowScope.() -> Unit
) {
    val colors = MaterialTheme.colorScheme
    val labelColor = when (role) {
        GymAlertDialogButtonRole.Cancel -> colors.onSurface
        GymAlertDialogButtonRole.Default -> colors.primary
        GymAlertDialogButtonRole.Destructive -> colors.error
    }
    val interactionSource = remember { MutableInteractionSource() }
    Button(
        onClick = onClick,
        modifier = modifier
            .heightIn(min = GymSpacing.MinimumTouch)
            .pressScale(interactionSource),
        enabled = enabled,
        colors = ButtonDefaults.buttonColors(
            containerColor = HeroTone.tile,
            contentColor = labelColor,
            disabledContainerColor = HeroTone.tile,
            disabledContentColor = labelColor.copy(alpha = 0.38f)
        ),
        elevation = null,
        contentPadding = PaddingValues(horizontal = GymSpacing.Medium, vertical = GymSpacing.Small),
        interactionSource = interactionSource
    ) {
        ProvideTextStyle(MaterialTheme.typography.titleSmall) { content() }
    }
}
