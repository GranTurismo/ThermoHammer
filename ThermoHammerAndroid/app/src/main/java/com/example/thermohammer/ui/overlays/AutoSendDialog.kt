package com.example.thermohammer.ui.overlays

import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import com.example.thermohammer.data.AutoSend
import com.example.thermohammer.ui.kit.Kit
import com.example.thermohammer.ui.theme.Forge

/**
 * The one-time question on the result screen: may this and later runs go to the public rankings by themselves.
 * Back and a tap outside answer "Not now" — a question never answered by accident with a yes.
 */
@Composable
fun AutoSendDialog(onAdd: () -> Unit, onNotNow: () -> Unit) {
    AlertDialog(
        onDismissRequest = onNotNow,
        containerColor = Forge.raised,
        title = { Text(AutoSend.DIALOG_TITLE, style = Kit.title(18f)) },
        text = { Text(AutoSend.DIALOG_BODY, style = Kit.body(14f)) },
        confirmButton = { TextButton(onClick = onAdd) { Text(AutoSend.DIALOG_ADD, style = Kit.title(15f, Forge.teal)) } },
        dismissButton = { TextButton(onClick = onNotNow) { Text(AutoSend.DIALOG_NOT_NOW, style = Kit.title(15f, Forge.ink1)) } }
    )
}
