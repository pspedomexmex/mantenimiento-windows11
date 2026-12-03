@{
    # Reglas que se consideran para marcar fallo en la Action.
    Severity = @('Error', 'Warning')

    # Reglas excluidas (con justificacion):
    ExcludeRules = @(
        # El script es una herramienta interactiva de consola y usa Write-Host
        # a proposito para dar salida con color al operador. No es un modulo que
        # exporte datos por el pipeline, por lo que esta regla no aplica.
        'PSAvoidUsingWriteHost'
    )
}
