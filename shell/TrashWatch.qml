import QtQuick
import Qt.labs.folderlistmodel

Item {
    id: tw
    property string path: ""
    readonly property int count: model.count
    FolderListModel {
        id: model
        folder: tw.path !== "" ? "file://" + tw.path : ""
        showDirs: true
        showHidden: true
        showDotAndDotDot: false
        sortField: FolderListModel.Unsorted
    }
}
