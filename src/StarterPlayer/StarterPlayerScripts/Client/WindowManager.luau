-- Ventanas del HUD con jerarquia padre -> hijas.
-- Cuando se cierra una ventana principal se cierran tambien las ventanas que se
-- abrieron desde ella (por ejemplo: si Admin se abre desde la ventana TAB, al
-- cerrar la ventana TAB se cierra Admin).
local WindowManager = {}

type WindowHandlers = {
	show: () -> (),
	hide: () -> (),
	isVisible: () -> boolean,
}

local windows: { [string]: WindowHandlers } = {}
local parents: { [string]: string } = {}
local children: { [string]: { [string]: boolean } } = {}

function WindowManager.register(id: string, handlers: WindowHandlers)
	windows[id] = handlers
	children[id] = children[id] or {}
end

local function detach(id: string)
	local parentId = parents[id]
	if parentId and children[parentId] then
		children[parentId][id] = nil
	end
	parents[id] = nil
end

local function hideSubtree(id: string)
	local kids = children[id]
	if kids then
		local childList = {}
		for childId in pairs(kids) do
			table.insert(childList, childId)
		end
		for _, childId in ipairs(childList) do
			hideSubtree(childId)
		end
		children[id] = {}
	end
	detach(id)
	local handlers = windows[id]
	if handlers then
		handlers.hide()
	end
end

-- Muestra la ventana. Si parentId viene indicado, la ventana queda registrada
-- como hija de esa ventana principal.
function WindowManager.show(id: string, parentId: string?)
	local handlers = windows[id]
	if not handlers then
		return
	end
	detach(id)
	if parentId and parentId ~= id and windows[parentId] then
		parents[id] = parentId
		children[parentId][id] = true
	end
	handlers.show()
end

-- Oculta la ventana y todas sus descendientes.
function WindowManager.hide(id: string)
	if not windows[id] then
		return
	end
	hideSubtree(id)
end

function WindowManager.toggle(id: string, force: boolean?, parentId: string?)
	local handlers = windows[id]
	if not handlers then
		return
	end
	local open = if force ~= nil then force else not handlers.isVisible()
	if open then
		WindowManager.show(id, parentId)
	else
		WindowManager.hide(id)
	end
end

function WindowManager.isOpen(id: string): boolean
	local handlers = windows[id]
	return handlers ~= nil and handlers.isVisible()
end

return WindowManager
