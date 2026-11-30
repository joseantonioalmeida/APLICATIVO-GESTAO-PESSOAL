package br.com.minhavida.minhavida

import androidx.core.content.FileProvider

/**
 * Entrega o APK baixado ao instalador do Android (content://, sem expor
 * o caminho). Classe própria para não colidir com o FileProvider de plugins.
 */
class ArquivosAtualizacao : FileProvider(R.xml.caminhos_atualizacao)
