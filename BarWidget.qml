import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

BarWidget {
  id: root
  moduleName: "sevos.power-thresholds"

  readonly property var service: root.bar && root.bar.shell ? root.bar.shell.serviceFor("sevos.power-thresholds") : null
  // Overridable for `omarchy agent look plugin --set`
  property int band: service ? service.band : -1
  property int level: service ? service.level : -1
  property var rows: service ? service.tableRows : []
  property bool rulesInvalid: service ? service.rulesInvalid : false

  readonly property bool lowered: band > 0
  property bool popupOpen: false
  function close() { popupOpen = false }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function profileLabel(name) {
    return strings.t("profile." + name)
  }

  function rangeLabel(row) {
    return strings.t("range").arg(Commons.I18n.formatNumber(row.from)).arg(Commons.I18n.formatNumber(row.to))
  }

  readonly property string tooltip: {
    if (rulesInvalid) return strings.t("tooltip.invalid")
    if (level < 0) return strings.t("tooltip.unknown")
    if (lowered) return strings.t("tooltip.below").arg(Commons.I18n.formatNumber(level)).arg(Commons.I18n.formatNumber(band))
    return strings.t("tooltip.base").arg(Commons.I18n.formatNumber(level))
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    // md-battery_arrow_down_outline below a threshold, md-battery_sync_outline above
    text: root.lowered ? "\u{F17DF} " + strings.t("bar.below").arg(Commons.I18n.formatNumber(root.band)) : "\u{F1835}"
    active: root.rulesInvalid
    tooltipText: root.tooltip
    onPressed: function(mouseButton) { root.popupOpen = !root.popupOpen }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(340))
    contentHeight: popup.fittedContentHeight(column.implicitHeight)

    Column {
      id: column
      width: parent.width
      spacing: Style.space(8)

      readonly property real rangeWidth: width * 0.28
      readonly property real profileWidth: (width - rangeWidth) / 2

      PlainText {
        text: strings.t("title")
        font.pixelSize: Style.font.subtitle
        font.bold: true
      }

      Row {
        width: parent.width
        PlainText { width: column.rangeWidth; text: strings.t("column.battery"); opacity: 0.6; font.pixelSize: Style.font.caption }
        PlainText { width: column.profileWidth; text: strings.t("column.ac"); opacity: 0.6; font.pixelSize: Style.font.caption }
        PlainText { width: column.profileWidth; text: strings.t("column.onBattery"); opacity: 0.6; font.pixelSize: Style.font.caption }
      }

      Repeater {
        model: root.rows
        Row {
          required property var modelData
          width: column.width
          PlainText {
            width: column.rangeWidth
            text: root.rangeLabel(modelData)
            current: modelData.current
          }
          PlainText {
            width: column.profileWidth
            text: Model.profileIcon(modelData.ac) + "  " + root.profileLabel(modelData.ac)
            current: modelData.current
          }
          PlainText {
            width: column.profileWidth
            text: Model.profileIcon(modelData.battery) + "  " + root.profileLabel(modelData.battery)
            current: modelData.current
          }
        }
      }

      PlainText {
        visible: root.rulesInvalid
        text: strings.t("invalid")
        color: Commons.Color.urgent
        wrapMode: Text.WordWrap
        width: parent.width
      }

      PlainText {
        text: root.level < 0 ? strings.t("tooltip.unknown") : strings.t("level").arg(Commons.I18n.formatNumber(root.level))
        opacity: 0.6
        font.pixelSize: Style.font.caption
      }

      PlainText {
        text: strings.t("hint")
        opacity: 0.6
        font.pixelSize: Style.font.caption
        wrapMode: Text.WordWrap
        width: parent.width
      }
    }
  }

  component PlainText: Text {
    property bool current: false
    textFormat: Text.PlainText
    color: current ? Commons.Color.accent : Commons.Color.popups.text
    font.family: Style.font.family
    font.pixelSize: Style.font.body
    font.bold: current
    elide: Text.ElideRight
  }
}
