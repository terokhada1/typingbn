subprojects {
    afterEvaluate {
        val ext = extensions.findByName("android")
        if (ext != null) {
            ext.javaClass.methods
                .filter {
                    (it.name == "setCompileSdk" || it.name == "setCompileSdkVersion") &&
                        it.parameterCount == 1 &&
                        (it.parameterTypes[0] == Int::class.javaPrimitiveType ||
                            it.parameterTypes[0] == java.lang.Integer::class.java)
                }
                .forEach {
                    try { it.invoke(ext, 36) } catch (e: Exception) { }
                }
        }
    }
}

